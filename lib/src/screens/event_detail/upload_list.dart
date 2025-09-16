import 'dart:io' show File;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

import '../upload/upload_model.dart' as um;

/// Sliver widget that displays the list of upload tasks.
///
/// - Shows a thumbnail preview (from memory, file path, or fallback).
/// - Displays a progress bar, status text, and error messages.
/// - If the list is empty, returns a small spacer.
class UploadList extends StatelessWidget {
  final List<um.UploadTask> tasks;

  const UploadList({super.key, required this.tasks});

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) {
      return const SliverToBoxAdapter(child: SizedBox(height: 8));
    }
    return SliverList.separated(
      itemCount: tasks.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final t = tasks[i];
        return ListTile(
          leading: _thumb(t.file),
          title: Text(
            t.file.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LinearProgressIndicator(value: _lpValue(t)),
              const SizedBox(height: 4),
              Text(
                _statusText(t),
                style: TextStyle(color: _statusColor(t)),
              ),
              if (t.error != null)
                Text(
                  t.error!,
                  style: const TextStyle(color: Colors.red),
                ),
            ],
          ),
        );
      },
    );
  }

  double? _lpValue(um.UploadTask t) => switch (t.status) {
    um.UploadStatus.queued => 0.0,
    um.UploadStatus.running => t.progress.clamp(0.0, 1.0),
    um.UploadStatus.success => 1.0,
    um.UploadStatus.failed || um.UploadStatus.canceled => null,
  };

  String _statusText(um.UploadTask t) => switch (t.status) {
    um.UploadStatus.queued => 'Queued',
    um.UploadStatus.running =>
    'Uploading: ${(t.progress * 100).toStringAsFixed(0)}%',
    um.UploadStatus.success => 'Success',
    um.UploadStatus.failed => 'Failed',
    um.UploadStatus.canceled => 'Canceled',
  };

  Color _statusColor(um.UploadTask t) => switch (t.status) {
    um.UploadStatus.queued => Colors.grey,
    um.UploadStatus.running => Colors.blueGrey,
    um.UploadStatus.success => Colors.green,
    um.UploadStatus.failed => Colors.red,
    um.UploadStatus.canceled => Colors.orange,
  };

  /// Returns a thumbnail for the given [PlatformFile].
  /// - Uses in-memory bytes (Web)
  /// - Falls back to local file (Native)
  /// - Defaults to a placeholder avatar
  Widget _thumb(PlatformFile f) {
    final hasBytes = f.bytes != null && f.bytes!.isNotEmpty;
    final hasPath = f.path != null && f.path!.isNotEmpty;
    if (hasBytes) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.memory(
          f.bytes!,
          width: 44,
          height: 44,
          fit: BoxFit.cover,
        ),
      );
    } else if (!kIsWeb && hasPath) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.file(
          File(f.path!),
          width: 44,
          height: 44,
          fit: BoxFit.cover,
        ),
      );
    }
    return const CircleAvatar(child: Icon(Icons.image));
  }
}
