import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';

import '../../data/network/api_client.dart';
import 'home_page.dart';
import 'login_page.dar.dart';

/// Splash screen that:
/// 1) Initializes the API client
/// 2) Checks for tokens
/// 3) Verifies access by calling a protected endpoint
/// 4) Navigates to Home or Login accordingly
class SplashPage extends StatefulWidget {
  static const routeName = '/';

  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  ApiClient? _api;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    // Simulate lightweight startup work (loading config, version check, etc.)
    await Future.delayed(const Duration(milliseconds: 300));

    // 1) Create the API client
    final api = await ApiClient.create();
    if (!mounted) return;
    _api = api;

    // 2) If either access or refresh token is missing → go to Login
    final hasTokens = await api.hasTokens();
    if (!mounted) return;
    if (!hasTokens) {
      _goTo(LoginPage.routeName);
      return;
    }

    // 3) Try a protected call; Fresh will refresh access token if needed.
    try {
      await api.getProfile();
      if (!mounted) return;
      _goTo(HomePage.routeName);
    } on DioException catch (e, st) {
      // If refresh also fails (e.g., 401), go to Login
      if (kDebugMode) {
        debugPrint('[Splash] getProfile failed: $e');
        debugPrint(st.toString());
      }
      if (!mounted) return;
      _goTo(LoginPage.routeName);
    } catch (e, st) {
      // Any unexpected error → fail safe to Login
      if (kDebugMode) {
        debugPrint('[Splash] unexpected error: $e');
        debugPrint(st.toString());
      }
      if (!mounted) return;
      _goTo(LoginPage.routeName);
    }
  }

  /// Replace the entire stack with the target route.
  void _goTo(String routeName) {
    Navigator.of(context).pushReplacementNamed(routeName);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: cs.surface,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const FlutterLogo(size: 88),
            const SizedBox(height: 16),
            Text(
              'Festify',
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 24),
            const SizedBox(
              width: 220,
              child: LinearProgressIndicator(),
            ),
            const SizedBox(height: 12),
            Text(
              'Preparing…',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
