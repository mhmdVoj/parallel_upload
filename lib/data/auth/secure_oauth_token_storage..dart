import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:fresh/fresh.dart';

class SecureOAuthTokenStorage implements TokenStorage<OAuth2Token> {
  final _s = const FlutterSecureStorage();
  static const _kAccess = 'accessToken';
  static const _kRefresh = 'refreshToken';

  @override
  Future<OAuth2Token?> read() async {
    final at = await _s.read(key: _kAccess);
    final rt = await _s.read(key: _kRefresh);
    if (at == null || rt == null) return null;
    return OAuth2Token(accessToken: at, refreshToken: rt);
  }

  @override
  Future<void> write(OAuth2Token token) async {
    if (token.accessToken != null) {
      await _s.write(key: _kAccess, value: token.accessToken);
    }
    if (token.refreshToken != null) {
      await _s.write(key: _kRefresh, value: token.refreshToken);
    }
  }

  @override
  Future<void> delete() async {
    await _s.delete(key: _kAccess);
    await _s.delete(key: _kRefresh);
  }
}
