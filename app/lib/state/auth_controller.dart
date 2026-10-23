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

  Future<void> bootstrap() async {
    await _auth.bootstrap();
    ready = true;
    notifyListeners();
  }

  Future<bool> signIn(String email, String password) async {
    return _run(() => _auth.signIn(email: email, password: password));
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

  Future<bool> updateProfile({String? name, String? bio}) async {
    return _run(() => _auth.updateProfile(name: name, bio: bio));
  }

  Future<void> deleteAccount() async {
    busy = true;
    notifyListeners();
    try {
      await _auth.deleteAccount();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  AuthService get service => _auth;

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
