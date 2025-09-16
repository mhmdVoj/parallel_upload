import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;

import '../../../data/network/api_client.dart';
import '../upload/i_upload_manager.dart';
import '../upload/upload_factory.dart';
import '../upload/upload_model.dart' as um;

/// Simple mixin to track current app lifecycle state.
///
/// This does **not** implement [WidgetsBindingObserver] itself;
/// instead, the owning widget should observe lifecycle changes
/// and forward them via [onLifecycleChanged].
mixin LifecycleAware {
  AppLifecycleState lifecycle = AppLifecycleState.resumed;

  void onLifecycleChanged(AppLifecycleState state) {
    lifecycle = state;
  }

  /// Decide whether to prefer background uploads.
  /// - On Web → always false
  /// - On Android/iOS → true if app is not in [AppLifecycleState.resumed]
  bool shouldUseBackground() =>
      !kIsWeb && lifecycle != AppLifecycleState.resumed;
}

/// Controller for Event Detail page.
///
/// Responsibilities:
/// - Provides image picking ([pickImages]).
/// - Builds the appropriate [IUploadManager] (foreground vs. background).
/// - Enqueues files for upload.
/// - Handles disposal of the manager.
class EventDetailController with LifecycleAware {
  final ApiClient api;
  final String baseUrl;
  final String endpoint;
  final String eventKey;

  IUploadManager? uploader;

  EventDetailController({
    required this.api,
    required this.baseUrl,
    required this.endpoint,
    required this.eventKey,
  });

  /// Opens a file picker for selecting images.
  Future<List<PlatformFile>> pickImages() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: true,
      withData: kIsWeb,
    );
    return res?.files ?? const [];
  }

  /// Builds a new [IUploadManager] based on lifecycle state or [forceBg].
  IUploadManager buildUploader({
    required um.OnTaskUpdated onUpdate,
    bool? forceBg,
  }) {
    uploader?.dispose();

    final preferBackground = forceBg ?? shouldUseBackground();

    uploader = UploadFactory.create(
      api: api,
      baseUrl: baseUrl,
      endpoint: endpoint,
      eventKey: eventKey,
      onUpdate: onUpdate,
      preferBackground: preferBackground,
    );
    return uploader!;
  }

  /// Enqueue files for upload with the current uploader.
  Future<void> enqueue(List<PlatformFile> files) =>
      uploader!.enqueue(files);

  /// Dispose of the current uploader (if any).
  void dispose() => uploader?.dispose();
}
