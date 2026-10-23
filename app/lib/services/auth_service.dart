import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../models/app_user.dart';
import 'local_store.dart';

class AuthException implements Exception {
  AuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

class AuthService {
  AuthService(this._store);

  final LocalStore _store;
  static const _sessionKey = 'relay.session_user_id';
  static const _usersKey = 'relay.users';
  static const _uuid = Uuid();

  AppUser? currentUser;

  Future<void> bootstrap() async {
    final sessionId = _store.readString(_sessionKey);
    if (sessionId == null) return;
    currentUser = _findUserById(sessionId);
  }

  Future<AppUser> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    final normalized = email.trim().toLowerCase();
    _validateCredentials(name: name, email: normalized, password: password);

    final users = _loadUsers();
    if (users.any((u) => (u['email'] as String) == normalized)) {
      throw AuthException('An account with that email already exists.');
    }

    final user = AppUser(
      id: _uuid.v4(),
      name: name.trim(),
      email: normalized,
      bio: 'New on Relay',
      avatarSeed: name.trim(),
    );

    users.add({
      ...user.toJson(),
      'passwordHash': _hash(password),
    });
    await _store.writeJsonList(_usersKey, users);
    await _store.writeString(_sessionKey, user.id);
    currentUser = user;
    return user;
  }

  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty || password.isEmpty) {
      throw AuthException('Email and password are required.');
    }

    final users = _loadUsers();
    Map<String, dynamic>? match;
    for (final user in users) {
      if (user['email'] == normalized) {
        match = user;
        break;
      }
    }

    if (match == null || match['passwordHash'] != _hash(password)) {
      throw AuthException('Invalid email or password.');
    }

    final user = AppUser.fromJson(match);
    await _store.writeString(_sessionKey, user.id);
    currentUser = user;
    return user;
  }

  Future<void> signOut() async {
    await _store.remove(_sessionKey);
    currentUser = null;
  }

  Future<AppUser> updateProfile({String? name, String? bio}) async {
    final user = currentUser;
    if (user == null) throw AuthException('Not signed in.');

    final updated = user.copyWith(
      name: name?.trim().isEmpty == true ? user.name : name?.trim(),
      bio: bio,
    );

    final users = _loadUsers();
    final index = users.indexWhere((u) => u['id'] == user.id);
    if (index >= 0) {
      users[index] = {
        ...users[index],
        ...updated.toJson(),
      };
      await _store.writeJsonList(_usersKey, users);
    }

    currentUser = updated;
    return updated;
  }

  List<AppUser> directory({String? excludingId}) {
    return _loadUsers()
        .map(AppUser.fromJson)
        .where((u) => u.id != excludingId)
        .toList();
  }

  AppUser? userById(String id) => _findUserById(id);

  List<Map<String, dynamic>> _loadUsers() => _store.readJsonList(_usersKey);

  AppUser? _findUserById(String id) {
    for (final user in _loadUsers()) {
      if (user['id'] == id) return AppUser.fromJson(user);
    }
    return null;
  }

  void _validateCredentials({
    required String name,
    required String email,
    required String password,
  }) {
    if (name.trim().length < 2) {
      throw AuthException('Name must be at least 2 characters.');
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      throw AuthException('Enter a valid email address.');
    }
    if (password.length < 6) {
      throw AuthException('Password must be at least 6 characters.');
    }
  }

  String _hash(String password) =>
      sha256.convert(utf8.encode('relay::$password')).toString();
}
