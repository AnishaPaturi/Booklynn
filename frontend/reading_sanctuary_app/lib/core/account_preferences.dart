import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../features/authentication/data/services/session_storage.dart';

/// The account is captured when a store opens so pending writes cannot be
/// redirected into a different account's keys.
class AccountPreferences {
  AccountPreferences(this._prefs, this.accountId, {bool scoped = true})
      : _prefix =
            scoped ? 'booklynn.account.${accountId ?? 'signed-out'}.' : '';

  final SharedPreferences _prefs;
  final String? accountId;
  final String _prefix;

  static bool get isScoped => kIsWeb || Platform.isAndroid || Platform.isIOS;

  static String? _accountId(SharedPreferences prefs) {
    if (prefs.getBool('booklynn_secure_session') != true &&
        prefs.getString('sanctuary_auth_token')?.isNotEmpty != true)
      return null;
    try {
      final user = jsonDecode(prefs.getString('sanctuary_auth_user') ?? '');
      final id = user['userId'] ?? user['id'];
      return id is String && RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id)
          ? id
          : null;
    } catch (_) {
      return null;
    }
  }

  static Future<AccountPreferences> getInstance() async {
    final prefs = await SharedPreferences.getInstance();
    final owner = kIsWeb
        ? (await getAuthSessionStorage().loadSession())?.user.id
        : _accountId(prefs);
    return AccountPreferences(prefs, owner, scoped: isScoped);
  }

  static Future<AccountPreferences> forAccount(String? owner) async {
    return AccountPreferences(await SharedPreferences.getInstance(), owner,
        scoped: isScoped);
  }

  static Future<Directory> documentsDirectory() async {
    final prefs = await SharedPreferences.getInstance();
    final owner = _accountId(prefs) ?? 'signed-out';
    final root = await getApplicationDocumentsDirectory();
    return isScoped ? Directory('${root.path}/booklynn-accounts/$owner') : root;
  }

  /// iOS can assign a new container UUID during an update. Keep stable
  /// catalog IDs and resolve only the known, account-owned suffix on disk.
  static String relocateMedia(
      String path, String owner, String support, String docs) {
    if (path.startsWith('content://')) return path;
    if (!path.contains('/booklynn-accounts/') && !path.contains('/accounts/'))
      return path;
    if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(owner))
      throw StateError('Invalid account');
    final parts = path.split('/');
    if (parts.any((p) => p == '..' || p == '.' || p.contains('\\')))
      throw StateError('Invalid media path');
    final book = parts.lastIndexOf('accounts');
    final document = parts.lastIndexOf('booklynn-accounts');
    final index = book > document ? book : document;
    if (index < 0 || index + 3 >= parts.length || parts[index + 1] != owner)
      throw StateError('Media belongs to another account');
    final folder = parts[index + 2];
    if (index == book &&
        folder == 'booklynn-books' &&
        parts.length == index + 4) {
      return '$support/${parts.skip(index).join('/')}';
    }
    if (index == document &&
        (folder == 'audiobook-media' || folder == 'voice-recordings' ||
            folder == 'sanctuary_offline')) {
      return '$docs/${parts.skip(index).join('/')}';
    }
    return path;
  }

  Future<String> resolveMediaPath(String path) async {
    if (!isScoped ||
        path.startsWith('content://') ||
        (!path.contains('/accounts/') && !path.contains('/booklynn-accounts/')))
      return path;
    return relocateMedia(
        path,
        accountId ?? 'signed-out',
        (await getApplicationSupportDirectory()).path,
        (await getApplicationDocumentsDirectory()).path);
  }

  String storageKey(String key) => '$_prefix$key';

  String? getString(String key) => _prefs.getString(storageKey(key));
  bool? getBool(String key) => _prefs.getBool('$_prefix$key');
  double? getDouble(String key) => _prefs.getDouble('$_prefix$key');
  List<String>? getStringList(String key) =>
      _prefs.getStringList('$_prefix$key');
  Set<String> getKeys() => _prefs
      .getKeys()
      .where((key) => key.startsWith(_prefix))
      .map((key) => key.substring(_prefix.length))
      .toSet();

  Future<bool> setString(String key, String value) =>
      _prefs.setString('$_prefix$key', value);
  Future<bool> setBool(String key, bool value) =>
      _prefs.setBool('$_prefix$key', value);
  Future<bool> setDouble(String key, double value) =>
      _prefs.setDouble('$_prefix$key', value);
  Future<bool> setStringList(String key, List<String> value) =>
      _prefs.setStringList('$_prefix$key', value);
  Future<bool> remove(String key) => _prefs.remove('$_prefix$key');
  Future<void> reload() => _prefs.reload();
}
