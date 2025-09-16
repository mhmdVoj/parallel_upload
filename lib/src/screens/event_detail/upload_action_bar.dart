import 'package:flutter/material.dart';

/// Bottom action bar for starting uploads.
///
/// - Shows a button with loading states for "initializing" or "picking".
/// - Disabled when [disabled] is true.
class UploadActionBar extends StatelessWidget {
  final bool disabled;
  final VoidCallback onPressed;
  final bool initializing;
  final bool picking;

  const UploadActionBar({
    super.key,
    required this.disabled,
    required this.onPressed,
    required this.initializing,
    required this.picking,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: SizedBox(
        height: 52,
        child: FilledButton.icon(
          onPressed: disabled ? null : onPressed,
          icon: (initializing || picking)
              ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
              : const Icon(Icons.file_upload),
          label: Text(
            initializing
                ? 'Preparing connection...'
                : (picking ? 'Preparing...' : 'Select and start uploads'),
          ),
        ),
      ),
    );
  }
}
