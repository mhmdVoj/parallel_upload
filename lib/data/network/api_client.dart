import 'package:dio/dio.dart';
import 'package:fresh/fresh.dart';
import 'package:fresh_dio/fresh_dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../auth/secure_oauth_token_storage..dart';
import 'dart:convert';

/// 1) مدل توکن بر اساس OAuth2Token آمادهٔ fresh
///    (accessToken + refreshToken داخلی داره)
typedef AppToken = OAuth2Token;

/// 2) Storage امن (پیاده‌سازی ساده با secure storage)
class SecureTokenStorage implements TokenStorage<AppToken> {
  final _s = const FlutterSecureStorage();
  static const _kAccess = 'accessToken';
  static const _kRefresh = 'refreshToken';

  @override
  Future<void> delete() async {
    await _s.delete(key: _kAccess);
    await _s.delete(key: _kRefresh);
  }

  @override
  Future<AppToken?> read() async {
    final at = await _s.read(key: _kAccess);
    final rt = await _s.read(key: _kRefresh);
    if (at == null || rt == null) return null;
    return OAuth2Token(accessToken: at, refreshToken: rt);
  }

  @override
  Future<void> write(AppToken token) async {
    if (token.accessToken != null) {
      await _s.write(key: _kAccess, value: token.accessToken);
    }
    if (token.refreshToken != null) {
      await _s.write(key: _kRefresh, value: token.refreshToken);
    }
  }
}

class ApiClient {
  final Dio dio;
  final Fresh<OAuth2Token> fresh;

  ApiClient._(this.dio, this.fresh);

  static Future<ApiClient> create() async {
    final dio = Dio(BaseOptions(baseUrl: 'https://api-dev.fstfy.com/api'));

    // از Storage امن سازگار با fresh استفاده کن
    final storage = SecureOAuthTokenStorage();

    final fresh = Fresh.oAuth2(
      tokenStorage: storage,
      refreshToken: (token, client) async {
        final res = await client.post(
          'https://api-dev.fstfy.com/api/Identity/refresh-token',
          data: {'refreshToken': token?.refreshToken}, // token نال نیست
          options: Options(headers: {'Authorization': null}), // بدون Bearer
        );

        // پاسخ سرورت مثل verify داخل "data" توکن‌ها رو می‌ده
        final root = res.data as Map<String, dynamic>;
        final map = root['data'] is Map<String, dynamic> ? root['data'] as Map<String, dynamic> : root;

        final newAccess = map['accessToken'] as String?;
        final newRefresh = (map['refreshToken'] as String?) ?? token?.refreshToken;

        if (newAccess == null) {
          throw StateError('refresh-token response missing accessToken');
        }

        return OAuth2Token(
          accessToken: newAccess,
          refreshToken: newRefresh,
        );
      },
      tokenHeader: (t) => {'Authorization': 'Bearer ${t.accessToken}'},
    );

    // مهم: اینترسپتور fresh را به dio اضافه کن
    dio.interceptors.add(fresh);

    // Logger (موقتاً هدرها هم روشن تا Authorization را ببینی)
    assert(() {
      dio.interceptors.add(
        LogInterceptor(
          request: true,
          requestHeader: true,
          // موقتاً true برای دیباگ
          requestBody: true,
          responseHeader: false,
          responseBody: true,
          error: true,
        ),
      );
      return true;
    }());

    return ApiClient._(dio, fresh);
  }

  /// بررسی وجود هر دو توکن (access, refresh)
  Future<bool> hasTokens() async {
    final t = await fresh.token; // از storage داخلی fresh
    return t?.accessToken != null && t?.refreshToken != null;
  }

  /// نمونهٔ درخواست محافظت‌شده: اگر 401 بیاد، fresh خودش refresh را صدا می‌زند.
  Future<Response<dynamic>> getProfile() async {
    return dio.get('/Identity/Get-User-Profile');
  }

  Future<UpcomingEventsDTO> getUpcomingEvents() async {
    final res = await dio.get('/Event/GetUpcomingEvents');
    final root = res.data as Map<String, dynamic>;
    final data = (root['data'] as Map<String, dynamic>?) ?? const {};

    List<EventSummary> _mapList(dynamic list, {required bool isHost}) {
      final l = (list as List?) ?? const [];
      return l
          .map((e) => (e as Map<String, dynamic>))
          .map((m) {
            final title = (m['title'] as String?) ?? '';
            final key = (m['key'] as String?) ?? (m['key']?.toString() ?? '');
            return EventSummary(
              key: key,
              title: title,
              isHost: isHost,
            );
          })
          .where((e) => e.key.isNotEmpty)
          .toList();
    }

    return UpcomingEventsDTO(
      hostEvents: _mapList(data['eventsAsHost'], isHost: true),
      guestEvents: _mapList(data['eventsAsGuest'], isHost: false),
    );
  }

  Future<void> sendOtp({required String phoneNumber}) async {
    await dio.post('/Identity/sendOTP', data: {'identifier': phoneNumber});
  }

  Future<void> verifyOtp({
    required String identifier,
    required String code,
  }) async {
    final res = await dio.post('/Identity/verifyOTP', data: {
      'identifier': identifier,
      'code': code,
    });
    final data = res.data['data'] as Map<String, dynamic>;
    final at = data['accessToken'] as String?;
    final rt = data['refreshToken'] as String?;
    if (at == null || rt == null) {
      throw StateError('Tokens missing in verifyOTP response');
    }
    await fresh.setToken(OAuth2Token(accessToken: at, refreshToken: rt));
  }
}

class EventSummary {
  final String key; // یا id
  final String title;
  final bool isHost;

  const EventSummary({
    required this.key,
    required this.title,
    required this.isHost,
  });
}

// DTO برای صفحهٔ لیست
class UpcomingEventsDTO {
  final List<EventSummary> hostEvents;
  final List<EventSummary> guestEvents;

  const UpcomingEventsDTO({
    required this.hostEvents,
    required this.guestEvents,
  });
}

// in: lib/data/network/api_client.dart

extension TokenFreshness on ApiClient {
  Future<void> refreshIfStale({double threshold = 0.60}) async {
    final t = await fresh.token;
    final at = t?.accessToken;
    final rt = t?.refreshToken;

    // اگر توکن نداریم، کاری از دست‌مون برنمیاد
    if (at == null || at.isEmpty || rt == null || rt.isEmpty) return;

    // سعی می‌کنیم JWT را decode کنیم تا exp/iat را بخوانیم
    final claims = _decodeJwtClaimsOrNull(at);
    if (claims == null) {
      // اگر accessToken JWT نبود، برای اطمینان پیش‌دستانه رفرش کن (یا می‌تونی صرف‌نظر کنی)
      await _refreshNow(rt);
      return;
    }

    final exp = (claims['exp'] as num?)?.toInt();
    final iat = ((claims['iat'] ?? claims['nbf']) as num?)?.toInt(); // بعضی بک‌اندها iat ندارند
    if (exp == null) return; // بدون exp، چیزی برای سنجش نداریم

    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final start = iat ?? (exp - 3600); // اگر iat نبود، فرض ۱ ساعت قبل از exp
    final life = exp - start;
    final used = (now - start).clamp(0, life);
    final ratio = life <= 0 ? 1.0 : used / life;

    if (ratio >= threshold) {
      await _refreshNow(rt);
    }
  }

  Map<String, dynamic>? _decodeJwtClaimsOrNull(String jwt) {
    try {
      final parts = jwt.split('.');
      if (parts.length != 3) return null;
      String norm(String s) => s.padRight(s.length + (4 - s.length % 4) % 4, '=').replaceAll('-', '+').replaceAll('_', '/');
      final payload = utf8.decode(base64Url.decode(norm(parts[1])));
      return jsonDecode(payload) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> _refreshNow(String refreshToken) async {
    // همان کدی که در fresh.refreshToken گذاشته‌ای، اینجا مستقیم صدا می‌زنیم
    final res = await dio.post(
      '/Identity/refresh-token',
      data: {'refreshToken': refreshToken},
      options: Options(headers: {'Authorization': null}), // بدون Bearer
    );
    final root = res.data as Map<String, dynamic>;
    final map = root['data'] is Map<String, dynamic> ? root['data'] as Map<String, dynamic> : root;

    final newAccess = map['accessToken'] as String?;
    final newRefresh = (map['refreshToken'] as String?) ?? refreshToken;
    if (newAccess == null) {
      throw StateError('refresh-token response missing accessToken');
    }
    await fresh.setToken(OAuth2Token(accessToken: newAccess, refreshToken: newRefresh));
  }
}
