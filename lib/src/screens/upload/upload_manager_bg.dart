// lib/ui/event/upload_manager_background.dart
import 'dart:io';
import 'package:uuid/uuid.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:file_picker/file_picker.dart';

// Use alias to avoid name clashes with your own UploadTask
import 'package:background_downloader/background_downloader.dart' as bd;

import '../../../data/network/api_client.dart';
import 'i_upload_manager.dart';
import 'upload_model.dart' as um;

/// Background upload manager that delegates work to [background_downloader].
///
/// Features:
/// - Persists uploads across app restarts (iOS URLSession / Android WorkManager).
/// - Updates UI tasks ([um.UploadTask]) through the [onUpdate] callback.
/// - Requires iOS/Android with background modes; not supported on Web.
class BackgroundUploadManager implements IUploadManager {
  final ApiClient api;
  final String baseUrl, endpoint, eventKey;
  final um.OnTaskUpdated onUpdate;

  final _uuid = const Uuid();

  /// Maps taskId → UI model task
  final _map = <String, um.UploadTask>{};

  BackgroundUploadManager({
    required this.api,
    required this.baseUrl,
    required this.endpoint,
    required this.eventKey,
    required this.onUpdate,
  }) {
    // Central listener for downloader updates
    bd.FileDownloader().updates.listen((u) {
      if (u is bd.TaskProgressUpdate) {
        final t = _map[u.task.taskId];
        if (t != null) {
          t.status = um.UploadStatus.running;
          t.progress = u.progress; // 0..1
          onUpdate(t);
        }
      } else if (u is bd.TaskStatusUpdate) {
        final t = _map[u.task.taskId];
        if (t == null) return;
        switch (u.status) {
          case bd.TaskStatus.enqueued:
            t.status = um.UploadStatus.queued;
            break;
          case bd.TaskStatus.running:
            t.status = um.UploadStatus.running;
            break;
          case bd.TaskStatus.complete:
            t.status = um.UploadStatus.success;
            t.progress = 1.0;
            break;
          case bd.TaskStatus.failed:
            t.status = um.UploadStatus.failed;
            t.error ??= 'Upload failed';
            break;
          case bd.TaskStatus.canceled:
            t.status = um.UploadStatus.canceled;
            break;
          default:
            break;
        }
        onUpdate(t);
      }
    });
  }

  /// Prepare fresh auth headers for background tasks.
  Future<Map<String, String>> _authHeaders() async {
    await api.refreshIfStale(threshold: 0.60);
    final t = await api.fresh.token;
    final at = t?.accessToken ?? '';
    if (at.isEmpty) throw StateError('Empty access token');
    return {'Authorization': 'Bearer $at'};
  }

  /// Ensure the file exists in app's temporary directory.
  /// For in-memory files (bytes), writes them out to a temp file.
  Future<String> _ensureLocal(PlatformFile f) async {
    if (f.path != null && f.path!.isNotEmpty) return f.path!;
    if (f.bytes == null) throw StateError('File bytes are null');
    final dir = await getTemporaryDirectory();
    final path = p.join(dir.path, f.name);
    await File(path).writeAsBytes(f.bytes!, flush: true);
    return path;
  }

  @override
  Future<void> enqueue(List<PlatformFile> files) async {
    if (kIsWeb) {
      throw UnsupportedError('Background upload is not supported on Web');
    }

    await bd.FileDownloader().start();
    final headers = await _authHeaders();

    for (final f in files) {
      // Create and store the UI task
      final id = _uuid.v4();
      final uiTask = um.UploadTask(id: id, file: f);
      _map[id] = uiTask;
      onUpdate(uiTask);

      final path = await _ensureLocal(f);

      // Background downloader task
      final task = bd.UploadTask(
        url: '$baseUrl$endpoint',
        filename: p.basename(path),
        baseDirectory: bd.BaseDirectory.temporary,
        fields: {'EventKey': eventKey},
        fileField: 'Photos',
        headers: headers,
        updates: bd.Updates.statusAndProgress,
        taskId: id, // keep consistent with our UI model
      );

      await bd.FileDownloader().enqueue(task);
    }
  }

  @override
  void dispose() {
    // Nothing to clean up; tasks are persisted by background_downloader
  }
}
