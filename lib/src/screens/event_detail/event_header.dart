import 'package:flutter/material.dart';

import '../../../data/network/api_client.dart';

/// Displays event details (title, key, role) and an upload section header.
class EventHeader extends StatelessWidget {
  final EventSummary event;

  const EventHeader({super.key, required this.event});

  @override
  Widget build(BuildContext context) {
    final role = event.isHost ? 'Host' : 'Guest';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          event.title.isEmpty ? 'Event' : event.title,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(Icons.key, size: 18),
            const SizedBox(width: 6),
            Expanded(
              // <-- add
              child: Text('Key: ${event.key}', overflow: TextOverflow.ellipsis),
            ),
            const SizedBox(width: 16),
            const Icon(Icons.person_pin, size: 18),
            const SizedBox(width: 6),
            Text('Role: $role'),
          ],
        ),
        const SizedBox(height: 16),
        const Divider(),
        const SizedBox(height: 8),
        Text(
          'Upload Status',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ],
    );
  }
}
