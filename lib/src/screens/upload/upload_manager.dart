// lib/ui/event/upload_manager.dart
import 'dart:isolate';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:uuid/uuid.dart';

import '../../../data/network/api_client.dart';
import 'upload_model.dart';
import 'upload_isolate.dart';

/// Foreground upload manager using isolates and Dio.
///
/// Features:
/// - Queues multiple uploads
/// - Runs up to [maxConcurrent] uploads in parallel
/// - Refreshes the access token once (single-flight) before uploads
/// - Sends progress and completion updates back via [OnTaskUpdated]
class UploadManager {
  final ApiClient api;
  final String baseUrl;   // Example: 'https://api-dev.fstfy.com/api'
  final String endpoint;  // Upload path, e.g. '/Event/{key}/UploadPhoto'
  final String eventKey;
  final OnTaskUpdated onUpdate;
  final int maxConcurrent;

  final _uuid = const Uuid();
  final List<UploadTask> _all = [];
  int _running = 0;
  int _cursor = 0; // position in the queue

  // Single-flight refresh guard
  Future<void>? _refreshInFlight;

  UploadManager({
    required this.api,
    required this.baseUrl,
    required this.endpoint,
    required this.eventKey,
    required this.onUpdate,
    this.maxConcurrent = 3,
  });

  List<UploadTask> get tasks => List.unmodifiable(_all);

  /// Enqueue multiple files for upload.
  Future<void> enqueue(List<PlatformFile> files) async {
    for (final f in files) {
      final t = UploadTask(id: _uuid.v4(), file: f);
      _all.add(t);
      onUpdate(t);
    }
    _pump();
  }

  /// Pumps the queue: start new uploads if slots are available.
  void _pump() {
    while (_running < maxConcurrent && _cursor < _all.length) {
      final t = _all[_cursor++];
      _startOne(t);
    }
  }

  /// Refresh the access token only once (single-flight).
  Future<String> _prepareAccessToken() async {
    _refreshInFlight ??= api.refreshIfStale(threshold: 0.60);
    try {
      await _refreshInFlight;
    } finally {
      // Reset so that next call can evaluate again.
      _refreshInFlight = null;
    }

    final token = await api.fresh.token;
    final at = token?.accessToken;
    if (at == null || at.isEmpty) {
      throw StateError('No access token available for upload');
    }
    return at;
  }

  /// Start a single file upload in an isolate.
  Future<void> _startOne(UploadTask t) async {
    _running++;
    t.status = UploadStatus.running;
    t.progress = 0.0;
    onUpdate(t);

    try {
      // 1) Ensure token is fresh (single-flight)
      final at = await _prepareAccessToken();

      // 2) Create a receive port for isolate messages
      final port = ReceivePort();

      // 3) Build sendable file reference
      final fileRef = IsolateFileRef(
        name: t.file.name,
        path: kIsWeb ? null : t.file.path,
        bytes: kIsWeb ? t.file.bytes : null,
      );

      final args = IsolateUploadArgs(
        port: port.sendPort,
        baseUrl: baseUrl,
        endpoint: endpoint,
        accessToken: at,
        eventKey: eventKey,
        file: fileRef,
        taskId: t.id,
      );

      // 4) Spawn isolate to perform the upload
      await Isolate.spawn(uploadEntryPoint, args);

      // 5) Listen for messages (progress / done)
      await for (final msg in port) {
        if (msg is UploadProgressMsg && msg.taskId == t.id) {
          t.progress = msg.progress;
          onUpdate(t);
        } else if (msg is UploadDoneMsg && msg.taskId == t.id) {
          if (msg.ok) {
            t.progress = 1.0;
            t.status = UploadStatus.success;
          } else {
            t.status = UploadStatus.failed;
            t.error = msg.error ?? 'Upload failed';
          }
          onUpdate(t);
          port.close();
          break;
        }
      }
    } catch (e) {
      t.status = UploadStatus.failed;
      t.error = e.toString();
      onUpdate(t);
    } finally {
      _running--;
      _pump(); // Start the next file in the queue
    }
  }
}
