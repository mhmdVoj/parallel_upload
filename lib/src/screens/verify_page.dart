import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';

import '../../data/network/api_client.dart';
import 'home_page.dart';

/// Verification page where the user enters the OTP code
/// they received for the identifier (phone/email).
class VerifyPage extends StatefulWidget {
  static const routeName = '/verify';

  const VerifyPage({super.key});

  @override
  State<VerifyPage> createState() => _VerifyPageState();
}

class _VerifyPageState extends State<VerifyPage> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  ApiClient? _api;
  String? _identifier;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _setup();
  }

  Future<void> _setup() async {
    try {
      final api = await ApiClient.create();
      if (!mounted) return;
      setState(() => _api = api);
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[Verify] Failed to init ApiClient: $e');
        debugPrint(st.toString());
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Read identifier passed from LoginPage (usually phone number)
    _identifier ??= ModalRoute.of(context)?.settings.arguments as String?;
  }

  String? _validateCode(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return 'Enter the verification code';
    if (s.length < 4) return 'Invalid code';
    return null;
  }

  Future<void> _onVerify() async {
    if (!_formKey.currentState!.validate()) return;
    if (_api == null) return;

    final id = (_identifier ?? '').trim();
    if (id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid identifier')),
      );
      return;
    }

    setState(() => _loading = true);
    try {
      await _api!.verifyOtp(
        identifier: id,
        code: _codeController.text.trim(),
      );

      if (!mounted) return;

      // Tokens are stored (via Fresh + SecureStorage) → navigate to Home
      Navigator.of(context).pushNamedAndRemoveUntil(
        HomePage.routeName,
            (route) => false,
      );
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[Verify] verifyOtp failed: $e');
        debugPrint(st.toString());
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Verification failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Verify OTP')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Identifier', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              TextFormField(
                initialValue: _identifier,
                readOnly: true, // read-only since it’s passed from previous page
                decoration: const InputDecoration(border: OutlineInputBorder()),
              ),
              const SizedBox(height: 16),
              Text('Verification code',
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              TextFormField(
                controller: _codeController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  hintText: 'Enter the code',
                  border: OutlineInputBorder(),
                ),
                validator: _validateCode,
                enabled: !_loading,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _loading ? null : _onVerify,
                icon: _loading
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
                    : const Icon(Icons.verified),
                label: Text(_loading ? 'Verifying…' : 'Verify & Continue'),
              ),
              const SizedBox(height: 8),
              Text(
                'After verification, you will be redirected to the home page.',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
