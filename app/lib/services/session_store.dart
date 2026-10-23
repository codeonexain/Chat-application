import 'local_store.dart';

class SessionStore {
  SessionStore(this._store);

  final LocalStore _store;
  static const _access = 'relay.access_token';
  static const _refresh = 'relay.refresh_token';
  static const _user = 'relay.user_json';
  static const _device = 'relay.device_json';

  Future<void> save({
    required String accessToken,
    required String refreshToken,
    required Map<String, dynamic> user,
    required Map<String, dynamic> device,
  }) async {
    await _store.writeString(_access, accessToken);
    await _store.writeString(_refresh, refreshToken);
    await _store.writeJson(_user, user);
    await _store.writeJson(_device, device);
  }

  String? get accessToken => _store.readString(_access);
  String? get refreshToken => _store.readString(_refresh);
  Map<String, dynamic>? get user => _store.readJson(_user);
  Map<String, dynamic>? get device => _store.readJson(_device);

  Future<void> clear() async {
    await _store.remove(_access);
    await _store.remove(_refresh);
    await _store.remove(_user);
    await _store.remove(_device);
  }
}
