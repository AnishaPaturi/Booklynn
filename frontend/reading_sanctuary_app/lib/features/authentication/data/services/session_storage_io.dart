import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/auth_user.dart';
import 'session_storage_interface.dart';

class IoAuthSessionStorage implements AuthSessionStorage {
  static const String _tokenKey = 'sanctuary_auth_token';
  static const String _userKey = 'sanctuary_auth_user';
  static const String _sessionMarker = 'booklynn_secure_session';
  static const _secure = FlutterSecureStorage();
  bool get _android =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Future<void> saveSession(
      {required String token, required AuthUser user}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_android) {
        await _secure.write(key: _tokenKey, value: token);
        await prefs.setString(
            _userKey, jsonEncode(user.toJson()..remove('token')));
        await prefs.setBool(_sessionMarker, true);
        await prefs.remove(_tokenKey);
      } else {
        await prefs.setString(_tokenKey, token);
        await prefs.setString(_userKey, jsonEncode(user.toJson()));
      }
    } catch (e) {
      debugPrint('Error saving session to persistent storage: $e');
    }
  }

  @override
  Future<AuthSessionData?> loadSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString(_tokenKey);
      final token =
          _android ? await _secure.read(key: _tokenKey) ?? legacy : legacy;
      final userJson = prefs.getString(_userKey);
      if (token == null ||
          token.isEmpty ||
          userJson == null ||
          userJson.isEmpty) {
        return null;
      }
      final userMap = jsonDecode(userJson) as Map<String, dynamic>;
      final user = AuthUser.fromJson(userMap);
      if (_android) {
        if (legacy != null) {
          await _secure.write(key: _tokenKey, value: token);
          await prefs.remove(_tokenKey);
        }
        if (userMap.containsKey('token')) {
          userMap.remove('token');
          await prefs.setString(_userKey, jsonEncode(userMap));
        }
        if (prefs.getBool(_sessionMarker) != true) {
          await prefs.setBool(_sessionMarker, true);
        }
      }
      return AuthSessionData(token: token, user: user);
    } catch (e) {
      debugPrint('Error loading session from persistent storage: $e');
      return null;
    }
  }

  @override
  Future<void> clearSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_sessionMarker);
      await prefs.remove(_tokenKey);
      await prefs.remove(_userKey);
      if (_android) await _secure.delete(key: _tokenKey);
    } catch (e) {
      debugPrint('Error clearing session from persistent storage: $e');
    }
  }
}

AuthSessionStorage createPlatformSessionStorage() => IoAuthSessionStorage();
