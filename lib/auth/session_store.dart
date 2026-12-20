import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../chat/odoo_discuss.dart' show validatedOrigin, ChatFailure;

class SessionEnded extends ChatFailure {
  const SessionEnded() : super('انتهت جلسة أودو. سجّل الدخول من جديد.');
}

/// A single device account. Never serialize a password, OTP or registration cookie.
class SavedSession {
  final String server, database, cookie;
  final int uid;
  final DateTime? expires;
  const SavedSession(this.server, this.database, this.uid, this.cookie, this.expires);

  String encode() => jsonEncode({'server': server, 'database': database, 'uid': uid,
    'cookie': cookie, 'expires': expires?.millisecondsSinceEpoch});

  factory SavedSession.decode(String value) {
    final data = jsonDecode(value);
    if (data is! Map || data['server'] is! String || data['database'] is! String ||
        (data['database'] as String).trim().isEmpty || data['uid'] is! int ||
        (data['uid'] as int) < 1 || data['cookie'] is! String ||
        !RegExp(r'^[a-zA-Z0-9_-]{32,256}$').hasMatch(data['cookie']) ||
        (data['expires'] != null && data['expires'] is! int)) {
      throw const FormatException();
    }
    final origin = validatedOrigin(data['server'] as String);
    if (origin.origin != data['server']) throw const FormatException();
    return SavedSession(origin.origin, data['database'] as String, data['uid'] as int,
      data['cookie'] as String, data['expires'] == null ? null :
        DateTime.fromMillisecondsSinceEpoch(data['expires'] as int, isUtc: true));
  }
}

abstract interface class LoginStore {
  Future<SavedSession?> read();
  Future<void> write(SavedSession session);
  Future<void> clear();
}

class DeviceLoginStore implements LoginStore {
  static const _key = 'matjari.odoo.session.v1';
  static const _storage = FlutterSecureStorage(aOptions: AndroidOptions(resetOnError: false));
  const DeviceLoginStore();

  @override
  Future<SavedSession?> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    try {
      return SavedSession.decode(raw);
    } catch (_) {
      await clear();
      throw const SessionEnded();
    }
  }

  @override
  Future<void> write(SavedSession session) => _storage.write(key: _key, value: session.encode());
  @override
  Future<void> clear() => _storage.delete(key: _key);
}
