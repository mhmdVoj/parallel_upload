import 'package:file_picker/file_picker.dart';
import 'package:parallel_upload/src/screens/upload/upload_model.dart' as um;

import '../../../data/network/api_client.dart';
import 'i_upload_manager.dart';

// Import your existing isolate-based manager with an alias
import 'upload_manager.dart' as fg;

/// Foreground upload manager.
///
/// Wraps the isolate-based [fg.UploadManager] which:
/// - Uses Dio + Isolates for parallel uploads
/// - Supports progress updates via [um.OnTaskUpdated]
/// - Respects [maxConcurrent] limit
///
/// Unlike [BackgroundUploadManager], uploads here only work
/// while the app is in the foreground.
class ForegroundUploadManager implements IUploadManager {
  final fg.UploadManager _inner;

  ForegroundUploadManager({
    required ApiClient api,
    required String baseUrl,
    required String endpoint,
    required String eventKey,
    required um.OnTaskUpdated onUpdate,
    int maxConcurrent = 3,
  }) : _inner = fg.UploadManager(
    api: api,
    baseUrl: baseUrl,
    endpoint: endpoint,
    eventKey: eventKey,
    maxConcurrent: maxConcurrent,
    onUpdate: onUpdate,
  );

  @override
  Future<void> enqueue(List<PlatformFile> files) => _inner.enqueue(files);

  @override
  void dispose() {
    // Nothing to clean up; isolates exit after finishing their task
  }
}
