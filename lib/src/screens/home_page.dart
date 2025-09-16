import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';

import '../../data/network/api_client.dart';
import 'event_detail/event_detail_page.dart';

class HomePage extends StatefulWidget {
  static const routeName = '/home';
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  ApiClient? _api;
  Future<_UpcomingEventsViewData>? _future;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      final api = await ApiClient.create();
      if (!mounted) return;
      setState(() {
        _api = api;
        _future = _fetchUpcoming(api);
      });
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[Home] Failed to init ApiClient: $e');
        debugPrint(st.toString());
      }
      // keep _future null → loader stays. Optionally show a dialog/snackbar here.
    }
  }

  Future<_UpcomingEventsViewData> _fetchUpcoming(ApiClient api) async {
    try {
      final dto = await api.getUpcomingEvents();
      return _UpcomingEventsViewData(
        host: dto.hostEvents,
        guest: dto.guestEvents,
      );
    } on DioException catch (e, st) {
      if (kDebugMode) {
        debugPrint('[Home] getUpcomingEvents DioException: $e');
        debugPrint(st.toString());
      }
      return Future<_UpcomingEventsViewData>.error(e);
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[Home] getUpcomingEvents error: $e');
        debugPrint(st.toString());
      }
      return Future<_UpcomingEventsViewData>.error(e);
    }
  }

  void _retry() {
    final api = _api;
    if (api == null) return;
    setState(() => _future = _fetchUpcoming(api));
  }

  @override
  Widget build(BuildContext context) {
    final future = _future;

    return Scaffold(
      appBar: AppBar(title: const Text('Upcoming Events')),
      body: future == null
          ? const Center(child: CircularProgressIndicator())
          : FutureBuilder<_UpcomingEventsViewData>(
        future: future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snap.hasError) {
            return _ErrorView(
              message: 'Failed to load events',
              details: '${snap.error}',
              onRetry: _retry,
            );
          }

          final data = snap.data!;
          final cards = <Widget>[
            ...data.host.map((e) => _EventCard(
              title: e.title.isEmpty ? '(Untitled)' : e.title,
              badge: 'Host',
              onTap: () => _openEvent(e),
            )),
            ...data.guest.map((e) => _EventCard(
              title: e.title.isEmpty ? '(Untitled)' : e.title,
              badge: 'Guest',
              onTap: () => _openEvent(e),
            )),
          ];

          if (cards.isEmpty) {
            return const _EmptyView(text: 'No upcoming events found');
          }

          return RefreshIndicator(
            onRefresh: () async => _retry(),
            child: ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: cards.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) => cards[i],
            ),
          );
        },
      ),
    );
  }

  void _openEvent(EventSummary e) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => EventDetailPage(event: e)),
    );
  }
}

class _EventCard extends StatelessWidget {
  final String title;
  final String? badge;
  final VoidCallback? onTap;

  const _EventCard({
    required this.title,
    this.badge,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cs.outlineVariant),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title.isEmpty ? '(Untitled)' : title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 12),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badge!,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  final String text;
  const _EmptyView({required this.text});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(text, textAlign: TextAlign.center),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final String? details;
  final VoidCallback onRetry;

  const _ErrorView({
    required this.message,
    this.details,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, style: Theme.of(context).textTheme.titleMedium),
            if (details != null) ...[
              const SizedBox(height: 8),
              Text(details!, textAlign: TextAlign.center),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Simple view-model for the Home list
class _UpcomingEventsViewData {
  final List<EventSummary> host;
  final List<EventSummary> guest;
  const _UpcomingEventsViewData({
    required this.host,
    required this.guest,
  });
}
