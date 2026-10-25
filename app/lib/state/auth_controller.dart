import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';

class AuthController extends ChangeNotifier {
  AuthController(this._auth);

  final AuthService _auth;
  bool ready = false;
  bool busy = false;
  String? error;

  AppUser? get user => _auth.currentUser;
  bool get isSignedIn => user != null;
  String? get accessToken => _auth.accessToken;
  String? get deviceId => _auth.deviceId;

  Future<void> bootstrap() async {
    await _auth.bootstrap();
    ready = true;
    notifyListeners();
  }

  Future<bool> signIn(String email, String password) async {
    return _run(() => _auth.signIn(email: email, password: password));
  }

  Future<bool> linkWithCode(String code) async {
    return _run(() => _auth.linkWithCode(code));
  }

  Future<bool> requestEmailOtp({
    required String email,
    required String purpose,
  }) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await _auth.requestEmailOtp(email: email, purpose: purpose);
      busy = false;
      notifyListeners();
      return true;
    } on AuthException catch (e) {
      error = e.message;
      busy = false;
      notifyListeners();
      return false;
    } on ApiException catch (e) {
      error = e.message;
      busy = false;
      notifyListeners();
      return false;
    } catch (_) {
      error = 'Could not send code.';
      busy = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> signUpWithOtp({
    required String name,
    required String email,
    required String password,
    required String code,
  }) {
    return _run(
      () => _auth.signUpWithOtp(
        name: name,
        email: email,
        password: password,
        code: code,
      ),
    );
  }

  Future<bool> signInWithOtp({required String email, required String code}) {
    return _run(() => _auth.signInWithOtp(email: email, code: code));
  }

  Future<bool> signUp(String name, String email, String password) async {
    return _run(
      () => _auth.signUp(name: name, email: email, password: password),
    );
  }

  Future<void> signOut() async {
    await _auth.signOut();
    notifyListeners();
  }

  Future<void> logoutAll() async {
    busy = true;
    notifyListeners();
    try {
      await _auth.logoutAll();
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<bool> updateProfile({
    String? name,
    String? bio,
    String? avatarUrl,
  }) async {
    return _run(
      () => _auth.updateProfile(name: name, bio: bio, avatarUrl: avatarUrl),
    );
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await _auth.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      busy = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      error = e.message;
      busy = false;
      notifyListeners();
      return false;
    } catch (_) {
      error = 'Could not change password.';
      busy = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> forgotPassword(String email) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await _auth.forgotPassword(email);
      busy = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      error = e.message;
      busy = false;
      notifyListeners();
      return false;
    } catch (_) {
      busy = false;
      notifyListeners();
      return true; // anti-enumeration: treat as ok
    }
  }

  Future<bool> resetPassword({
    required String token,
    required String newPassword,
  }) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await _auth.resetPassword(token: token, newPassword: newPassword);
      busy = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      error = e.message;
      busy = false;
      notifyListeners();
      return false;
    } catch (_) {
      error = 'Could not reset password.';
      busy = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> deleteAccount(String password) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await _auth.deleteAccount(password);
    } on ApiException catch (e) {
      error = e.message;
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  AuthService get service => _auth;

  Future<List<Map<String, dynamic>>> listAccountSlots() async {
    return _auth.listAccountSlots();
  }

  Future<int> activeAccountSlot() async => _auth.activeAccountSlot();

  Future<bool> switchAccountSlot(int index) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      final ok = await _auth.switchAccountSlot(index);
      if (!ok) {
        error = 'Could not switch account';
      }
      busy = false;
      notifyListeners();
      return ok;
    } catch (e) {
      error = '$e';
      busy = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> parkCurrentAndSignInAnother() async {
    error = null;
    final ok = await _auth.parkCurrentAndSignInAnother();
    if (!ok) {
      error = 'Two accounts already saved';
      notifyListeners();
      return false;
    }
    currentUserClearedForSecondLogin();
    notifyListeners();
    return true;
  }

  void currentUserClearedForSecondLogin() {
    // AuthService still holds previous in-memory until AuthScreen signs in;
    // clear so UI shows signed-out for the second login flow.
    _auth.currentUser = null;
    _auth.accessToken = null;
    _auth.refreshToken = null;
    _auth.deviceId = null;
  }

  Future<bool> _run(Future<AppUser> Function() action) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await action();
      busy = false;
      notifyListeners();
      return true;
    } on AuthException catch (e) {
      error = e.message;
      busy = false;
      notifyListeners();
      return false;
    } on ApiException catch (e) {
      error = e.message;
      busy = false;
      notifyListeners();
      return false;
    } catch (_) {
      error = 'Something went wrong. Try again.';
      busy = false;
      notifyListeners();
      return false;
    }
  }

  void clearError() {
    if (error == null) return;
    error = null;
    notifyListeners();
  }
}
