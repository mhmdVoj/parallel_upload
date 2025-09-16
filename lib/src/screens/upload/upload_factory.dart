import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:parallel_upload/src/screens/upload/upload_manager_bg.dart';
import 'package:parallel_upload/src/screens/upload/upload_manager_foreground.dart';
import 'package:parallel_upload/src/screens/upload/upload_model.dart';
import '../../../data/network/api_client.dart';

import 'i_upload_manager.dart';

/// Factory class that creates an [IUploadManager].
///
/// - On Web → always uses [ForegroundUploadManager] (no true background).
/// - On Android/iOS:
///   - If [preferBackground] is true → [BackgroundUploadManager].
///   - Otherwise → [ForegroundUploadManager].
class UploadFactory {
  static IUploadManager create({
    required ApiClient api,
    required String baseUrl,
    required String endpoint,
    required String eventKey,
    required OnTaskUpdated onUpdate,
    bool preferBackground = true,
  }) {
    if (preferBackground && !kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      return BackgroundUploadManager(
        api: api,
        baseUrl: baseUrl,
        endpoint: endpoint,
        eventKey: eventKey,
        onUpdate: onUpdate,
      );
    }

    // Default → Foreground
    return ForegroundUploadManager(
      api: api,
      baseUrl: baseUrl,
      endpoint: endpoint,
      eventKey: eventKey,
      onUpdate: onUpdate,
    );
  }
}
