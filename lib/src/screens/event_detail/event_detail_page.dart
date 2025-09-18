import 'package:flutter/material.dart';
import 'package:parallel_upload/src/screens/event_detail/upload_action_bar.dart';
import 'package:parallel_upload/src/screens/event_detail/upload_list.dart';

import '../../../data/network/api_client.dart';
import 'event_detail_controller.dart';
import 'event_header.dart';
import '../upload/upload_model.dart' as um;

/// Event detail screen:
/// - Shows event header
/// - Lets the user pick images and start uploads
/// - Displays a list of current upload tasks
/// - Switches between foreground/background upload managers
///   based on app lifecycle state
class EventDetailPage extends StatefulWidget {
  final EventSummary event;

  const EventDetailPage({super.key, required this.event});

  @override
  State<EventDetailPage> createState() => _EventDetailPageState();
}

class _EventDetailPageState extends State<EventDetailPage>
    with WidgetsBindingObserver {
  ApiClient? _api;
  late EventDetailController _c;
  bool _initializing = true;
  bool _picking = false;

  final _tasks = <um.UploadTask>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initApi();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _c.onLifecycleChanged(state);
  }

  /// Initialize [ApiClient] and bind to controller.
  Future<void> _initApi() async {
    try {
      final api = await ApiClient.create();
      _c = EventDetailController(
        api: api,
        baseUrl: api.dio.options.baseUrl,
        endpoint: '/Photo/upload',
        eventKey: widget.event.key,
      );
      if (!mounted) return;
      setState(() {
        _api = api;
        _initializing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _initializing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to initialize API: $e')),
      );
    }
  }

  /// Pick images and enqueue them for upload.
  Future<void> _pickAndStartQueue() async {
    if (_api == null) return;
    setState(() => _picking = true);
    try {
      final useBg = _c.shouldUseBackground();
      final picked = await _c.pickImages();
      if (picked.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No files selected.')),
          );
        }
        return;
      }

      setState(() => _tasks.clear());

      // Build uploader with callback for UI updates
      _c.buildUploader(
          onUpdate: (t) {
            final i = _tasks.indexWhere((x) => x.id == t.id);
            setState(() {
              if (i == -1) {
                _tasks.add(t);
              } else {
                _tasks[i] = t;
              }
            });
          },
          forceBg: useBg);

      await _c.enqueue(picked);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to pick/upload: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.event;
    return Scaffold(
      appBar: AppBar(
        title: Text(e.title.isEmpty ? 'Event Detail' : e.title),
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: EventHeader(event: e),
            ),
          ),
          if (_initializing)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
          UploadList(tasks: _tasks),
          const SliverToBoxAdapter(child: SizedBox(height: 88)),
        ],
      ),
      bottomNavigationBar: UploadActionBar(
        disabled: _initializing || _picking,
        onPressed: _pickAndStartQueue,
        initializing: _initializing,
        picking: _picking,
      ),
    );
  }
}
