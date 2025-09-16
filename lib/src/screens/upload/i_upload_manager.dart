// lib/ui/event/i_upload_manager.dart
import 'package:file_picker/file_picker.dart';


abstract class IUploadManager {
  Future<void> enqueue(List<PlatformFile> files);
  void dispose() {}
}
