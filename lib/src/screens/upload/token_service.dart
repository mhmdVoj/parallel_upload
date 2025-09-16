import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:fresh/fresh.dart';
import '../../../../data/network/api_client.dart';

/// TokenService
/// - Provides single-flight token refresh (so concurrent refresh requests
///   collapse into a single network call).
/// - Exposes a helper to proactively refresh when a JWT is ~stale.
/// - Uses a "bare" Dio instance for /refresh-token to avoid Authorization
///   header injection by interceptors.
class TokenService {
  final ApiClient api;
  Future<String>? _refreshInFlight;

  TokenService(this.api);

  /// Returns the fraction [0..1] of JWT lifetime elapsed using iat/exp.
  static double? elapsedFraction(String jwt) {
    try {
      final parts = jwt.split('.');
      if (parts.length != 3) return null;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(_padB64(parts[1]))),
      ) as Map<String, dynamic>;
      final exp = (payload['exp'] as num?)?.toInt();
      final iat = ((payload['iat'] ?? payload['nbf']) as num?)?.toInt();
      if (exp == null || iat == null) return null;
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final total = exp - iat;
      if (total <= 0) return 1.0;
      final elapsed = (now - iat).clamp(0, total);
      return elapsed / total;
    } catch (_) {
      return null;
    }
  }

  /// Acquire an access token.
  /// - If [force] is false, and the current token hasn't passed [threshold]
  ///   of its lifetime, returns it as-is.
  /// - Otherwise performs a single-flight refresh: concurrent callers await
  ///   the same future and only one network call is executed.
  Future<String> acquire({double threshold = 0.7, bool force = false}) async {
    if (_refreshInFlight != null) return _refreshInFlight!;

    final t = await api.fresh.token;
    final at = t?.accessToken;
    if (at == null || at.isEmpty) {
      throw StateError('No access token in storage');
    }

    if (!force) {
      final frac = elapsedFraction(at);
      if (frac != null && frac < threshold) {
        return at;
      }
    }

    final c = Completer<String>();
    _refreshInFlight = c.future;

    () async {
      try {
        final tok = await _refreshBare();
        c.complete(tok.accessToken ?? '');
      } catch (e) {
        c.completeError(e);
      } finally {
        _refreshInFlight = null;
      }
    }();

    return _refreshInFlight!;
  }

  /// Refresh using a "bare" Dio to prevent Authorization header injection.
  Future<OAuth2Token> _refreshBare() async {
    final t = await api.fresh.token;
    final rt = t?.refreshToken;
    if (rt == null || rt.isEmpty) {
      throw StateError('No refresh token');
    }

    final bare = Dio(BaseOptions(baseUrl: api.dio.options.baseUrl));
    final res = await bare.post(
      '/Identity/refresh-token',
      data: {'refreshToken': rt},
      options: Options(headers: {'Accept': 'application/json'}),
    );

    final root = res.data as Map<String, dynamic>;
    final map = root['data'] is Map<String, dynamic>
        ? root['data'] as Map<String, dynamic>
        : root;

    final newAT = map['accessToken'] as String?;
    final newRT = (map['refreshToken'] as String?) ?? rt;
    if (newAT == null) {
      throw StateError('refresh-token response missing accessToken');
    }

    final tok = OAuth2Token(accessToken: newAT, refreshToken: newRT);
    await api.fresh.setToken(tok);
    return tok;
  }

  static String _padB64(String s) =>
      s.padRight(s.length + (4 - s.length % 4) % 4, '=')
          .replaceAll('-', '+')
          .replaceAll('_', '/');
}
