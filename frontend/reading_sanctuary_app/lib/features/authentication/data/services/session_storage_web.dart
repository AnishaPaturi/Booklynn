import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import '../models/auth_user.dart';
import 'session_storage_interface.dart';

class WebAuthSessionStorage implements AuthSessionStorage {
  static const _sessionKey = 'booklynn_auth_session';
  static const _legacyTokenKey = 'sanctuary_auth_token';
  static const _legacyUserKey = 'sanctuary_auth_user';

  @override
  Future<void> saveSession({
    required String token,
    required AuthUser user,
  }) async {
    try {
      _writeSession(token, user);
    } catch (_) {
      debugPrint('Could not save the Booklynn web session.');
    }
  }

  void _writeSession(String token, AuthUser user) {
    web.window.localStorage.setItem(
      _sessionKey,
      jsonEncode({
        'token': token,
        'user': user.toJson()..remove('token'),
      }),
    );
    _clearLegacySession();
  }

  @override
  Future<AuthSessionData?> loadSession() async {
    try {
      final saved = web.window.localStorage.getItem(_sessionKey);
      if (saved != null) {
        final session = jsonDecode(saved) as Map<String, dynamic>;
        final token = session['token'] as String;
        if (token.isEmpty) return null;
        final user = AuthUser.fromJson(session['user'] as Map<String, dynamic>);
        return AuthSessionData(token: token, user: user);
      }

      final legacy = web.window.sessionStorage;
      final token = legacy.getItem(_legacyTokenKey);
      final profile = legacy.getItem(_legacyUserKey);
      if (token == null || token.isEmpty || profile == null) return null;
      final user =
          AuthUser.fromJson(jsonDecode(profile) as Map<String, dynamic>);
      await saveSession(token: token, user: user);
      return AuthSessionData(token: token, user: user);
    } catch (_) {
      debugPrint('Could not restore the Booklynn web session.');
      return null;
    }
  }

  @override
  Future<void> clearSession() async {
    try {
      _clearLegacySession();
    } finally {
      web.window.localStorage.removeItem(_sessionKey);
    }
  }

  void _clearLegacySession() {
    final legacy = web.window.sessionStorage;
    legacy.removeItem(_legacyTokenKey);
    legacy.removeItem(_legacyUserKey);
  }
}

AuthSessionStorage createPlatformSessionStorage() => WebAuthSessionStorage();
