import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import 'api_client.dart';
import 'session_store.dart';

class AuthException implements Exception {
  AuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

class AuthService {
  AuthService(this._api, this._session);

  final ApiClient _api;
  final SessionStore _session;

  AppUser? currentUser;
  String? accessToken;
  String? refreshToken;
  String? deviceId;

  Future<void> bootstrap() async {
    accessToken = _session.accessToken;
    refreshToken = _session.refreshToken;
    final userJson = _session.user;
    final deviceJson = _session.device;
    if (accessToken == null || userJson == null) {
      currentUser = null;
      return;
    }
    currentUser = AppUser.fromJson(userJson);
    deviceId = deviceJson?['id'] as String?;
    try {
      final profile = await _api.get('/v1/me/profile');
      currentUser = currentUser!.copyWith(
        name: profile['display_name'] as String? ?? currentUser!.name,
        bio: profile['about'] as String? ?? currentUser!.bio,
        avatarUrl: profile['avatar_url'] as String?,
      );
    } on ApiException catch (e) {
      if (e.statusCode == 401 && refreshToken != null) {
        final ok = await tryRefresh();
        if (!ok) await signOut();
      }
    }
  }

  Future<AppUser> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final res = await _api.post('/v1/auth/signup', {
        'name': name.trim(),
        'email': email.trim().toLowerCase(),
        'password': password,
        ..._devicePayload(),
      });
      return _applySession(res);
    } on ApiException catch (e) {
      throw AuthException(e.message);
    }
  }

  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final res = await _api.post('/v1/auth/signin', {
        'email': email.trim().toLowerCase(),
        'password': password,
        ..._devicePayload(),
      });
      return _applySession(res);
    } on ApiException catch (e) {
      throw AuthException(e.message);
    }
  }

  Future<AppUser> linkWithCode(String code) async {
    try {
      final res = await _api.post('/v1/auth/device-link', {
        'code': code.trim().toUpperCase(),
        ..._devicePayload(),
      });
      return _applySession(res);
    } on ApiException catch (e) {
      throw AuthException(e.message);
    }
  }

  Future<void> requestEmailOtp({
    required String email,
    required String purpose,
  }) async {
    try {
      await _api.post('/v1/auth/otp/request', {
        'email': email.trim().toLowerCase(),
        'purpose': purpose,
      });
    } on ApiException catch (e) {
      throw AuthException(e.message);
    }
  }

  Future<AppUser> signUpWithOtp({
    required String name,
    required String email,
    required String password,
    required String code,
  }) async {
    try {
      final res = await _api.post('/v1/auth/otp/signup', {
        'name': name.trim(),
        'email': email.trim().toLowerCase(),
        'password': password,
        'code': code.trim(),
        ..._devicePayload(),
      });
      return _applySession(res);
    } on ApiException catch (e) {
      throw AuthException(e.message);
    }
  }

  Future<AppUser> signInWithOtp({
    required String email,
    required String code,
  }) async {
    try {
      final res = await _api.post('/v1/auth/otp/signin', {
        'email': email.trim().toLowerCase(),
        'code': code.trim(),
        ..._devicePayload(),
      });
      return _applySession(res);
    } on ApiException catch (e) {
      throw AuthException(e.message);
    }
  }

  Future<void> verifyEmailOtp({required String code, String? email}) async {
    try {
      await _api.post('/v1/auth/otp/verify-email', {
        'code': code.trim(),
        if (email != null) 'email': email.trim().toLowerCase(),
      });
    } on ApiException catch (e) {
      throw AuthException(e.message);
    }
  }

  Future<bool> tryRefresh() async {
    final rt = refreshToken ?? _session.refreshToken;
    if (rt == null) return false;
    try {
      final res = await _api.post('/v1/auth/token/refresh', {
        'refresh_token': rt,
      });
      await _applySession(res);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> signOut() async {
    try {
      if (accessToken != null) {
        try {
          await _api.delete('/v1/push/tokens');
        } catch (_) {}
        await _api.post('/v1/auth/logout');
      }
    } catch (_) {}
    await _session.clear();
    // Prefer remaining dual-account slot if any.
    final slots = _session.listSlots();
    if (slots.isNotEmpty && await _session.switchToSlot(0)) {
      accessToken = _session.accessToken;
      refreshToken = _session.refreshToken;
      final userJson = _session.user;
      final deviceJson = _session.device;
      currentUser =
          userJson == null ? null : AppUser.fromJson(userJson);
      deviceId = deviceJson?['id'] as String?;
      return;
    }
    accessToken = null;
    refreshToken = null;
    deviceId = null;
    currentUser = null;
  }

  Future<void> logoutAll() async {
    try {
      await _api.post('/v1/auth/logout-all');
    } catch (_) {}
    accessToken = null;
    refreshToken = null;
    deviceId = null;
    currentUser = null;
    await _session.clearAllSlots();
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _api.post('/v1/auth/password/change', {
      'current_password': currentPassword,
      'new_password': newPassword,
    });
  }

  Future<void> forgotPassword(String email) async {
    await _api.post('/v1/auth/password/forgot', {
      'email': email.trim().toLowerCase(),
    });
  }

  Future<void> resetPassword({
    required String token,
    required String newPassword,
  }) async {
    await _api.post('/v1/auth/password/reset', {
      'token': token.trim(),
      'new_password': newPassword,
    });
  }

  Future<AppUser> updateProfile({
    String? name,
    String? bio,
    String? avatarUrl,
  }) async {
    try {
      final res = await _api.patch('/v1/me/profile', {
        'display_name': name ?? currentUser?.name ?? '',
        'about': bio ?? currentUser?.bio ?? '',
        if (avatarUrl != null) 'avatar_url': avatarUrl,
      });
      currentUser = currentUser?.copyWith(
        name: res['display_name'] as String?,
        bio: res['about'] as String?,
        avatarUrl: res['avatar_url'] as String?,
      );
      if (currentUser != null) {
        await _session.save(
          accessToken: accessToken!,
          refreshToken: refreshToken!,
          user: currentUser!.toJson(),
          device: _session.device ?? {},
        );
      }
      return currentUser!;
    } on ApiException catch (e) {
      throw AuthException(e.message);
    }
  }

  Future<Map<String, dynamic>> getPrivacy() => _api.get('/v1/me/privacy');

  Future<Map<String, dynamic>> updatePrivacy(Map<String, dynamic> body) =>
      _api.patch('/v1/me/privacy', body);

  Future<List<dynamic>> listDevices() async {
    final res = await _api.get('/v1/devices');
    return (res['devices'] as List<dynamic>?) ?? [];
  }

  Future<void> revokeDevice(String id) async {
    await _api.delete('/v1/devices/$id');
  }

  Future<List<dynamic>> listBlocks() async {
    final res = await _api.get('/v1/blocks');
    return (res['blocks'] as List<dynamic>?) ?? [];
  }

  Future<void> blockUser(String userId) async {
    await _api.post('/v1/blocks', {'user_id': userId});
  }

  Future<void> unblockUser(String userId) async {
    await _api.delete('/v1/blocks/$userId');
  }

  Future<Uint8List> exportAccount() => _api.getBytes('/v1/account/export');

  Future<void> deleteAccount(String password) async {
    await _api.delete('/v1/account', body: {'password': password});
    await signOut();
  }

  List<Map<String, dynamic>> listAccountSlots() => _session.listSlots();

  int activeAccountSlot() => _session.activeSlot;

  Future<bool> switchAccountSlot(int index) async {
    final ok = await _session.switchToSlot(index);
    if (!ok) return false;
    accessToken = _session.accessToken;
    refreshToken = _session.refreshToken;
    final userJson = _session.user;
    final deviceJson = _session.device;
    if (userJson == null || accessToken == null) return false;
    currentUser = AppUser.fromJson(userJson);
    deviceId = deviceJson?['id'] as String?;
    try {
      final profile = await _api.get('/v1/me/profile');
      currentUser = currentUser!.copyWith(
        name: profile['display_name'] as String? ?? currentUser!.name,
        bio: profile['about'] as String? ?? currentUser!.bio,
        avatarUrl: profile['avatar_url'] as String?,
      );
    } catch (_) {}
    return true;
  }

  Future<bool> parkCurrentAndSignInAnother() async {
    return _session.parkCurrentForSecondLogin();
  }

  Future<AppUser> _applySession(Map<String, dynamic> res) async {
    final tokens = res['tokens'] as Map<String, dynamic>;
    final user = AppUser.fromJson(res['user'] as Map<String, dynamic>);
    final device = res['device'] as Map<String, dynamic>;
    accessToken = tokens['access_token'] as String;
    refreshToken = tokens['refresh_token'] as String;
    deviceId = device['id'] as String?;
    currentUser = user;
    await _session.save(
      accessToken: accessToken!,
      refreshToken: refreshToken!,
      user: user.toJson(),
      device: device,
    );
    return user;
  }

  Map<String, String> _devicePayload() {
    var platform = 'unknown';
    if (!kIsWeb) {
      try {
        if (Platform.isAndroid) platform = 'android';
        if (Platform.isIOS) platform = 'ios';
        if (Platform.isWindows) platform = 'windows';
        if (Platform.isMacOS) platform = 'macos';
      } catch (_) {}
    } else {
      platform = 'web';
    }
    return {
      'platform': platform,
      'device_name': 'Relay $platform',
      'app_version': '1.0.0',
    };
  }
}
