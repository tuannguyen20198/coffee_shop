// Phiên đăng nhập (ADR 0003): vé ngắn, vé dài, người đang đăng nhập; và chỗ cất phiên trên máy.
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Người đang đăng nhập, theo `user {id, email, role}` server trả ở việc 2.
class SessionUser {
  const SessionUser({
    required this.id,
    required this.email,
    required this.role,
  });

  final int id;
  final String email;

  /// `customer` / `staff` / `owner`. Chỉ để app chọn màn hiện; quyền thật do server kiểm.
  final String role;

  Map<String, Object> toJson() => {'id': id, 'email': email, 'role': role};

  static SessionUser? fromJson(Object? json) {
    if (json case {
      'id': final int id,
      'email': final String email,
      'role': final String role,
    }) {
      return SessionUser(id: id, email: email, role: role);
    }
    return null;
  }
}

/// Một phiên: vé ngắn (15 phút), giờ hết hạn của vé ngắn, vé dài (30 ngày), người dùng.
class Session {
  const Session({
    required this.accessToken,
    required this.accessExpiresAt,
    required this.refreshToken,
    required this.user,
  });

  final String accessToken;
  final DateTime accessExpiresAt;
  final String refreshToken;
  final SessionUser user;

  /// Vé ngắn còn dưới [margin] là coi như hết, để không gửi vé sắp hết hạn giữa đường.
  bool accessExpired(
    DateTime now, {
    Duration margin = const Duration(seconds: 30),
  }) => !now.add(margin).isBefore(accessExpiresAt);

  /// Cặp vé mới sau khi đổi vé (việc 3), giữ nguyên người dùng.
  Session withTokens({
    required String accessToken,
    required DateTime accessExpiresAt,
    required String refreshToken,
  }) => Session(
    accessToken: accessToken,
    accessExpiresAt: accessExpiresAt,
    refreshToken: refreshToken,
    user: user,
  );

  String encode() => jsonEncode({
    'access_token': accessToken,
    'access_expires_at': accessExpiresAt.toIso8601String(),
    'refresh_token': refreshToken,
    'user': user.toJson(),
  });

  /// Đọc lại phiên đã cất; hỏng hay thiếu ô thì trả null (coi như chưa đăng nhập).
  static Session? decode(String? raw) {
    if (raw == null) return null;
    try {
      if (jsonDecode(raw) case {
        'access_token': final String access,
        'access_expires_at': final String expiresAt,
        'refresh_token': final String refresh,
        'user': final Object userJson,
      }) {
        final user = SessionUser.fromJson(userJson);
        final expires = DateTime.tryParse(expiresAt);
        if (user == null || expires == null) return null;
        return Session(
          accessToken: access,
          accessExpiresAt: expires,
          refreshToken: refresh,
          user: user,
        );
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}

/// Chỗ cất phiên. Bản thật dùng két sắt của máy; test dùng [MemorySessionStore].
abstract class SessionStore {
  Future<Session?> read();
  Future<void> save(Session session);
  Future<void> clear();
}

/// Cất phiên trong Keychain (iOS) / Keystore (Android) qua gói flutter_secure_storage.
/// Không cất ở SharedPreferences hay file thường: ai đọc được bộ nhớ máy là lấy được vé.
class SecureSessionStore implements SessionStore {
  SecureSessionStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'caphego.session';
  final FlutterSecureStorage _storage;

  @override
  Future<Session?> read() async {
    try {
      return Session.decode(await _storage.read(key: _key));
    } catch (_) {
      // Két sắt hỏng hoặc không đọc được (ví dụ khôi phục máy): coi như chưa đăng nhập.
      return null;
    }
  }

  @override
  Future<void> save(Session session) =>
      _storage.write(key: _key, value: session.encode());

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// Cất phiên trong bộ nhớ (tắt app là mất). Chỉ dùng cho test.
class MemorySessionStore implements SessionStore {
  MemorySessionStore([this.session]);

  Session? session;
  int saves = 0;

  @override
  Future<Session?> read() async => session;

  @override
  Future<void> save(Session value) async {
    session = value;
    saves++;
  }

  @override
  Future<void> clear() async => session = null;
}
