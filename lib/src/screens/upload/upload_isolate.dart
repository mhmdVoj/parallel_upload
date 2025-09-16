// lib/ui/event/upload_isolate.dart
import 'dart:isolate';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http_parser/http_parser.dart';

/// Lightweight reference to a file that can safely be sent across isolates.
///
/// - On native platforms: [path] is used.
/// - On web: [bytes] is used.
class IsolateFileRef {
  final String name;
  final String? path;      // Native
  final Uint8List? bytes;  // Web

  const IsolateFileRef({required this.name, this.path, this.bytes});
}

/// Arguments passed into the upload isolate.
class IsolateUploadArgs {
  final SendPort port;
  final String baseUrl;
  final String endpoint;      // Example: '/Event/{key}/UploadPhoto'
  final String accessToken;   // Pre-checked/refreshed token
  final String eventKey;      // Optional: part of form or URL
  final IsolateFileRef file;  // Instead of PlatformFile
  final String taskId;        // For mapping messages

  const IsolateUploadArgs({
    required this.port,
    required this.baseUrl,
    required this.endpoint,
    required this.accessToken,
    required this.eventKey,
    required this.file,
    required this.taskId,
  });
}

/// Message sent back to UI reporting upload progress.
class UploadProgressMsg {
  final String taskId;
  final double progress; // 0..1

  UploadProgressMsg(this.taskId, this.progress);
}

/// Message sent back to UI when an upload finishes (success/failure).
class UploadDoneMsg {
  final String taskId;
  final bool ok;
  final String? error;

  UploadDoneMsg(this.taskId, this.ok, [this.error]);
}

/// Entry point for the isolate that performs the file upload.
Future<void> uploadEntryPoint(IsolateUploadArgs args) async {
  final port = args.port;
  final dio = Dio(
    BaseOptions(
      baseUrl: args.baseUrl,
      headers: {'Authorization': 'Bearer ${args.accessToken}'},
    ),
  );

  try {
    // --- Build MultipartFile ---
    MultipartFile mf;
    if (kIsWeb) {
      if (args.file.bytes == null) {
        port.send(UploadDoneMsg(args.taskId, false, 'bytes null on web'));
        return;
      }
      mf = MultipartFile.fromBytes(
        args.file.bytes!,
        filename: args.file.name,
        contentType: MediaType('image', _inferSubtype(args.file.name)),
      );
    } else {
      if (args.file.path == null) {
        port.send(UploadDoneMsg(args.taskId, false, 'file path null'));
        return;
      }
      mf = await MultipartFile.fromFile(
        args.file.path!,
        filename: args.file.name,
        contentType: MediaType('image', _inferSubtype(args.file.name)),
      );
    }

    // --- Build form data ---
    final form = FormData.fromMap({
      'EventKey': args.eventKey,
      'Photos': mf,
    });

    // --- Perform the upload ---
    await dio.post(
      args.endpoint,
      data: form,
      onSendProgress: (sent, total) {
        if (total > 0) {
          port.send(UploadProgressMsg(args.taskId, sent / total));
        }
      },
      options: Options(contentType: 'multipart/form-data'),
    );

    port.send(UploadDoneMsg(args.taskId, true));
  } catch (e) {
    port.send(UploadDoneMsg(args.taskId, false, e.toString()));
  }
}

/// Infer image subtype from file extension.
String _inferSubtype(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.png')) return 'png';
  if (n.endsWith('.webp')) return 'webp';
  if (n.endsWith('.jpeg') || n.endsWith('.jpg')) return 'jpeg';
  if (n.endsWith('.heic')) return 'heic';
  return 'jpeg';
}
