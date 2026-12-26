// Trạng thái đăng nhập của app: đang mở, chưa đăng nhập, đã đăng nhập.
// Màn hình nghe thay đổi qua ChangeNotifier (chưa dùng thư viện quản lý state ngoài).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'push_tokens.dart';
import 'session.dart';

enum AuthStatus { restoring, signedOut, signedIn }

class AuthController extends ChangeNotifier {
  AuthController(this.api, {PushTokenSource? pushSource})
    : push = pushSource == null ? null : PushRegistrar(api, pushSource) {
    api.onSessionExpired = _onSessionExpired;
  }

  final ApiClient api;

  /// Thông báo đẩy (việc 25, 26); null = nền tảng này / test không có thông báo đẩy.
  final PushRegistrar? push;
  AuthStatus _status = AuthStatus.restoring;

  AuthStatus get status => _status;
  SessionUser? get user => api.session?.user;

  /// Lúc mở app: có phiên đã cất trên máy thì vào thẳng, không hỏi server
  /// (mất mạng vẫn mở được; vé ngắn hết hạn thì lần gọi đầu tự đổi vé).
  Future<void> restore() async {
    final session = await api.restoreSession();
    _set(session == null ? AuthStatus.signedOut : AuthStatus.signedIn);
    if (session != null) unawaited(push?.start());
  }

  /// Việc 1: xin mã. Server luôn trả cùng một câu (kể cả email chưa có tài khoản).
  Future<void> requestCode(String email) =>
      api.send('POST', '/auth/otp', body: {'email': email}, withSession: false);

  /// Việc 2: nhập mã. Đúng thì cất phiên lên két sắt của máy và chuyển sang đã đăng nhập.
  Future<void> verifyCode(String email, String code) async {
    final data = await api.send(
      'POST',
      '/auth/otp/verify',
      body: {'email': email, 'code': code},
      withSession: false,
    );
    final session = _sessionFrom(data);
    if (session == null) throw const ApiException.network();
    await api.setSession(session);
    _set(AuthStatus.signedIn);
    // Đăng ký mã điện thoại ở phía sau, không bắt khách chờ (khách: việc 25; nhân viên: bỏ qua).
    unawaited(push?.start());
  }

  /// Hỏi lại server mình là ai (vai trò đổi sau khi mở quán).
  Future<void> reloadUser() async {
    final user = SessionUser.fromJson(await api.get('/me'));
    final session = api.session;
    if (user == null || session == null) return;
    await api.setSession(
      Session(
        accessToken: session.accessToken,
        accessExpiresAt: session.accessExpiresAt,
        refreshToken: session.refreshToken,
        user: user,
      ),
    );
    notifyListeners();
  }

  /// Việc 4: đăng xuất. Thu hồi vé dài ở server nếu gọi được; dù mất mạng vẫn xóa vé trên máy.
  Future<void> logout() async {
    // Xóa mã điện thoại trước (việc 26), lúc vé còn dùng được; lỗi thì vẫn đăng xuất.
    await push?.stop();
    final session = api.session;
    if (session != null) {
      try {
        await api.send(
          'POST',
          '/auth/logout',
          body: {'refresh_token': session.refreshToken},
          withSession: false,
        );
      } on ApiException {
        // Mất mạng: vé dài ở server tự hết sau 30 ngày; trên máy vẫn xóa ngay.
      }
    }
    await api.clearSession();
    _set(AuthStatus.signedOut);
  }

  /// Việc 6 (UC02): xóa tài khoản. Server hủy mọi vé; xong thì xóa phiên trên máy, về màn Đăng nhập.
  /// Lỗi (mất mạng, server chặn) → ném ApiException, vẫn đăng nhập như cũ để khách bấm lại.
  /// Nếu lần trước server đã xóa nhưng câu trả lời bị mất: lần bấm lại bị 401, đổi vé cũng hỏng
  /// (vé đã hủy) → ApiClient báo phiên hết → cũng về màn Đăng nhập.
  Future<void> deleteAccount() async {
    await api.delete('/me');
    await push?.stop(
      removeOnServer: false,
    ); // server đã xóa mọi mã của tài khoản
    await api.clearSession();
    _set(AuthStatus.signedOut);
  }

  void _onSessionExpired() {
    unawaited(
      push?.stop(removeOnServer: false),
    ); // vé đã hỏng, không gọi được việc 26
    _set(AuthStatus.signedOut);
  }

  void _set(AuthStatus next) {
    if (_status == next) return;
    _status = next;
    notifyListeners();
  }

  static Session? _sessionFrom(Object? data) {
    if (data case {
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
    return null;
  }
}
