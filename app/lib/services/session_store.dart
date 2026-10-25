import 'local_store.dart';

class SessionStore {
  SessionStore(this._store);

  final LocalStore _store;
  static const _access = 'relay.access_token';
  static const _refresh = 'relay.refresh_token';
  static const _user = 'relay.user_json';
  static const _device = 'relay.device_json';
  static const _activeSlot = 'relay.account_slot';
  static const _slots = 'relay.account_slots';
  static const maxSlots = 2;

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
    await _persistActiveSlot();
  }

  String? get accessToken => _store.readString(_access);
  String? get refreshToken => _store.readString(_refresh);
  Map<String, dynamic>? get user => _store.readJson(_user);
  Map<String, dynamic>? get device => _store.readJson(_device);

  int get activeSlot {
    final raw = _store.readString(_activeSlot);
    return int.tryParse(raw ?? '0') ?? 0;
  }

  Future<void> setActiveSlot(int index) async {
    await _store.writeString(_activeSlot, '$index');
  }

  List<Map<String, dynamic>> listSlots() {
    return _store.readJsonList(_slots);
  }

  Future<void> _persistActiveSlot() async {
    final slot = {
      'access_token': accessToken,
      'refresh_token': refreshToken,
      'user': user,
      'device': device,
    };
    if (accessToken == null || user == null) return;
    final slots = listSlots();
    var idx = activeSlot;
    if (idx < 0 || idx >= maxSlots) idx = 0;
    while (slots.length <= idx) {
      slots.add({});
    }
    // Replace same-user slot if present.
    final uid = user!['id'] as String?;
    if (uid != null) {
      for (var i = 0; i < slots.length; i++) {
        final u = slots[i]['user'] as Map<String, dynamic>?;
        if (u != null && u['id'] == uid) {
          idx = i;
          break;
        }
      }
    }
    if (slots.length <= idx) {
      while (slots.length <= idx && slots.length < maxSlots) {
        slots.add({});
      }
    }
    if (idx >= maxSlots) {
      idx = 0;
    }
    if (slots.length <= idx) {
      slots.add(slot);
    } else {
      slots[idx] = slot;
    }
    // Trim empty trailing
    final cleaned = slots
        .where((s) => (s['access_token'] as String?)?.isNotEmpty == true)
        .take(maxSlots)
        .toList();
    // Ensure active index points at this user
    var newActive = 0;
    for (var i = 0; i < cleaned.length; i++) {
      final u = cleaned[i]['user'] as Map<String, dynamic>?;
      if (u != null && u['id'] == uid) {
        newActive = i;
        cleaned[i] = slot;
        break;
      }
    }
    if (cleaned.isEmpty) cleaned.add(slot);
    await _store.writeJsonList(_slots, cleaned);
    await setActiveSlot(newActive);
  }

  Future<bool> switchToSlot(int index) async {
    final slots = listSlots();
    if (index < 0 || index >= slots.length) return false;
    final s = slots[index];
    final access = s['access_token'] as String?;
    final refresh = s['refresh_token'] as String?;
    final user = s['user'] as Map<String, dynamic>?;
    final device = s['device'] as Map<String, dynamic>? ?? {};
    if (access == null || refresh == null || user == null) return false;
    await _store.writeString(_access, access);
    await _store.writeString(_refresh, refresh);
    await _store.writeJson(_user, user);
    await _store.writeJson(_device, device);
    await setActiveSlot(index);
    return true;
  }

  /// Park current session into slots and clear active keys so a second login can proceed.
  Future<bool> parkCurrentForSecondLogin() async {
    if (accessToken == null || user == null) return false;
    await _persistActiveSlot();
    final slots = listSlots();
    if (slots.length >= maxSlots) return false;
    await _store.remove(_access);
    await _store.remove(_refresh);
    await _store.remove(_user);
    await _store.remove(_device);
    await setActiveSlot(slots.length); // next empty slot
    return true;
  }

  Future<void> clear() async {
    final uid = user?['id'] as String?;
    await _store.remove(_access);
    await _store.remove(_refresh);
    await _store.remove(_user);
    await _store.remove(_device);
    if (uid != null) {
      final slots = listSlots()
          .where((s) {
            final u = s['user'] as Map<String, dynamic>?;
            return u == null || u['id'] != uid;
          })
          .toList();
      await _store.writeJsonList(_slots, slots);
      await setActiveSlot(0);
    } else {
      await _store.writeJsonList(_slots, []);
      await setActiveSlot(0);
    }
  }

  Future<void> clearAllSlots() async {
    await _store.remove(_access);
    await _store.remove(_refresh);
    await _store.remove(_user);
    await _store.remove(_device);
    await _store.writeJsonList(_slots, []);
    await setActiveSlot(0);
  }
}
