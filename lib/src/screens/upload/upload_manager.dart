// ignore_for_file: cast_from_null_always_fails, unnecessary_null_comparison
import 'dart:async';
import 'dart:collection';
import 'dart:isolate';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:uuid/uuid.dart';
import '../../../data/network/api_client.dart';
import 'upload_model.dart';
import 'upload_isolate.dart';

/// Foreground upload manager using isolates and Dio.
class UploadManager {
  final ApiClient api;
  final String baseUrl;
  final String endpoint;
  final String eventKey;
  final OnTaskUpdated onUpdate;
  final int maxConcurrent;

  final _uuid = const Uuid();
  final List<UploadTask> _all = [];
  final Queue<UploadTask> _queue = Queue<UploadTask>();
  final Map<String, _TaskRuntime> _running = {};

  Future<void>? _refreshInFlight;
  bool _disposed = false;

  UploadManager({
    required this.api,
    required this.baseUrl,
    required this.endpoint,
    required this.eventKey,
    required this.onUpdate,
    this.maxConcurrent = 3,
  });

  List<UploadTask> get tasks => List.unmodifiable(_all);

  Future<void> enqueue(List<PlatformFile> files) async {
    if (_disposed) return;
    for (final f in files) {
      final t = UploadTask(id: _uuid.v4(), file: f);
      t.status = UploadStatus.queued;
      t.progress = 0.0;
      _all.add(t);
      _queue.add(t);
      onUpdate(t);
    }
    _pump();
  }

  void cancel(String taskId) {
    if (_disposed) return;

    final runtime = _running.remove(taskId);
    if (runtime != null) {
      runtime.task.status = UploadStatus.canceled;
      runtime.task.error = 'Canceled by user';
      onUpdate(runtime.task);

      runtime.kill(Isolate.immediate);
      runtime.completer.completeError(StateError('Canceled'));
      runtime.close();
      _pump();
      return;
    }

    final queued = _queue.firstWhere(
      (t) => t.id == taskId,
      orElse: () => null as UploadTask,
    );
    if (queued != null) {
      _queue.remove(queued);
      queued.status = UploadStatus.canceled;
      queued.error = 'Canceled by user';
      onUpdate(queued);
      _pump();
    }
  }

  void cancelAll() {
    if (_disposed) return;

    // running
    final runningIds = _running.keys.toList();
    for (final id in runningIds) {
      cancel(id);
    }

    // queued
    while (_queue.isNotEmpty) {
      final t = _queue.removeFirst();
      t.status = UploadStatus.canceled;
      t.error = 'Canceled by user';
      onUpdate(t);
    }
  }

  void dispose({bool cancelRunning = false}) {
    if (_disposed) return;
    _disposed = true;

    if (cancelRunning) {
      cancelAll();
    } else {
      for (final rt in _running.values) {
        rt.close();
      }
      _running.clear();
      _queue.clear();
    }
  }

  void _pump() {
    if (_disposed) return;
    while (_running.length < maxConcurrent && _queue.isNotEmpty) {
      final t = _queue.removeFirst();
      _startOne(t);
    }
  }

  Future<String> _prepareAccessToken() async {
    _refreshInFlight ??= api.refreshIfStale(threshold: 0.60);
    try {
      await _refreshInFlight;
    } finally {
      _refreshInFlight = null;
    }

    final token = await api.fresh.token;
    final at = token?.accessToken;
    if (at == null || at.isEmpty) {
      throw StateError('No access token available for upload');
    }
    return at;
  }

  Future<void> _startOne(UploadTask t) async {
    if (_disposed) return;

    // mark running
    t.status = UploadStatus.running;
    t.progress = 0.0;
    onUpdate(t);

    final port = ReceivePort();
    final exitPort = ReceivePort();
    final errorPort = ReceivePort();
    final completer = Completer<void>();
    final runtime = _TaskRuntime(
      task: t,
      port: port,
      exitPort: exitPort,
      errorPort: errorPort,
      completer: completer,
    );

    _running[t.id] = runtime;

    try {
      // 1) Ensure token is fresh
      final at = await _prepareAccessToken();

      // 2) Build sendable file reference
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

      // 3) Spawn isolate with error/exit wiring
      final iso = await Isolate.spawn(
        uploadEntryPoint,
        args,
        onExit: exitPort.sendPort,
        onError: errorPort.sendPort,
      );
      runtime.isolate = iso;

      // 4) Wire listeners
      final progressSub = port.listen((msg) {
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
          completer.complete();
        }
      });

      final exitSub = exitPort.listen((_) {
        // اگر قبل از ارسال UploadDoneMsg خارج شد
        if (!completer.isCompleted &&
            t.status != UploadStatus.success &&
            t.status != UploadStatus.failed &&
            t.status != UploadStatus.canceled) {
          t.status = UploadStatus.failed;
          t.error = t.error ?? 'Isolate exited prematurely';
          onUpdate(t);
          completer.completeError(StateError('premature-exit'));
        }
      });

      final errorSub = errorPort.listen((err) {
        // err: [error, stackTrace] از isolate می‌آید
        t.status = UploadStatus.failed;
        t.error = err?.toString() ?? 'Isolate error';
        onUpdate(t);
        if (!completer.isCompleted) {
          completer.completeError(StateError('isolate-error: $err'));
        }
      });

      runtime.attachSubs(
        progress: progressSub,
        exit: exitSub,
        error: errorSub,
      );

      // 5) Wait for completion (success/failed/canceled)
      await completer.future;
    } catch (e) {
      t.status = UploadStatus.failed;
      t.error = e.toString();
      onUpdate(t);
    } finally {
      // cleanup
      runtime.kill(Isolate.beforeNextEvent);
      await runtime.close();

      // remove from running + schedule next
      _running.remove(t.id);
      _pump();
    }
  }
}

class _TaskRuntime {
  _TaskRuntime({
    required this.task,
    required this.port,
    required this.exitPort,
    required this.errorPort,
    required this.completer,
  });

  final UploadTask task;
  final ReceivePort port;
  final ReceivePort exitPort;
  final ReceivePort errorPort;
  final Completer<void> completer;

  Isolate? isolate;
  StreamSubscription? _progressSub;
  StreamSubscription? _exitSub;
  StreamSubscription? _errorSub;

  void attachSubs({
    required StreamSubscription progress,
    required StreamSubscription exit,
    required StreamSubscription error,
  }) {
    _progressSub = progress;
    _exitSub = exit;
    _errorSub = error;
  }

  Future<void> close() async {
    await _progressSub?.cancel();
    await _exitSub?.cancel();
    await _errorSub?.cancel();
    port.close();
    exitPort.close();
    errorPort.close();
  }

  void kill([int priority = Isolate.beforeNextEvent]) {
    isolate?.kill(priority: priority);
  }
}
