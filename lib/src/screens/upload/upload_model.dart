// lib/ui/event/upload_models.dart
import 'package:file_picker/file_picker.dart';

/// Status of an upload task.
enum UploadStatus {
  queued,
  running,
  success,
  failed,
  canceled,
}

/// Represents a single file upload task.
///
/// - Each task has a unique [id] (usually a UUID).
/// - Wraps the original [file] selected by the user.
/// - Tracks [status], [progress], and optional [error].
class UploadTask {
  final String id;
  final PlatformFile file;
  UploadStatus status;
  double progress; // 0..1
  String? error;

  UploadTask({
    required this.id,
    required this.file,
    this.status = UploadStatus.queued,
    this.progress = 0.0,
    this.error,
  });
}

/// Callback type used by upload managers to report task updates.
typedef OnTaskUpdated = void Function(UploadTask task);
