/// The signed-in NetEase account. Flutter has its own store, but on the first
/// launch it reads the Compose build's `SharedPreferences("mygo_session")`
/// through the platform channel, so an update never asks for the QR again.
library;

import 'package:shared_preferences/shared_preferences.dart';

import 'platform.dart';

class Account {
  const Account(this.userId, this.nickname, this.avatar);

  final int userId;
  final String nickname;
  final String avatar;

  String get initial => nickname.isEmpty ? '我' : nickname.substring(0, 1);
}

class SessionData {
  const SessionData(this.cookie, this.account);

  final String cookie;
  final Account account;
}

class SessionStore {
  static const String _kCookie = 'mygo.cookie';
  static const String _kUid = 'mygo.uid';
  static const String _kName = 'mygo.name';
  static const String _kAvatar = 'mygo.avatar';

  static Future<SessionData?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_kName);
    if (name != null) {
      return SessionData(
        prefs.getString(_kCookie) ?? '',
        Account(
          prefs.getInt(_kUid) ?? 0,
          name,
          prefs.getString(_kAvatar) ?? '',
        ),
      );
    }
    final legacy = await PlatformBridge.legacySession();
    if (legacy == null) return null;
    final legacyName = legacy['name'];
    if (legacyName is! String || legacyName.isEmpty) return null;
    final cookie = legacy['cookie'] is String
        ? legacy['cookie']! as String
        : '';
    final account = Account(
      legacy['uid'] is int ? legacy['uid']! as int : 0,
      legacyName,
      legacy['avatar'] is String ? legacy['avatar']! as String : '',
    );
    // Migrate once into Flutter's store; afterwards the native prefs are ignored.
    await save(cookie, account);
    return SessionData(cookie, account);
  }

  static Future<void> save(String cookie, Account account) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kCookie, cookie);
    await prefs.setInt(_kUid, account.userId);
    await prefs.setString(_kName, account.nickname);
    await prefs.setString(_kAvatar, account.avatar);
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kCookie);
    await prefs.remove(_kUid);
    await prefs.remove(_kName);
    await prefs.remove(_kAvatar);
    // The old install's prefs still hold the account; leaving them would log
    // the next launch straight back in after a sign-out.
    await PlatformBridge.clearLegacySession();
  }
}
