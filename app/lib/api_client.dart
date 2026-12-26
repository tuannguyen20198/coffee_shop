// Gọi server CàPhê Go. Mọi lần gọi đều đi qua đây để:
// - kèm vé `Authorization: Bearer <access_token>` khi đang đăng nhập (ADR 0003);
// - vé ngắn sắp hết hoặc server báo 401 thì tự đổi vé bằng vé dài (việc 3) rồi gọi lại MỘT lần;
// - đổi vé chỉ một lần một lúc (docs/api.md: hai lần cùng lúc bị coi là dùng lại vé, mọi phiên bị thu hồi);
// - lỗi server trả `ApiException` có `message` tiếng Việt lấy thẳng từ server.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'live_socket.dart';
import 'session.dart';

/// Lỗi khi gọi server. [message] là câu tiếng Việt để hiện cho người dùng.
class ApiException implements Exception {
  const ApiException({
    required this.status,
    required this.code,
    required this.message,
    this.details = const {},
  });

  /// Không gọi được server (mất mạng, quá giờ chờ, trả về không phải JSON).
  const ApiException.network()
    : status = 0,
      code = networkCode,
      message = 'Mất mạng, thử lại',
      details = const {};

  static const networkCode = 'NETWORK';

  final int status;
  final String code;
  final String message;
  final Map<String, dynamic> details;

  bool get isNetwork => code == networkCode;

  /// Câu lỗi của từng ô (`details.fields`), ví dụ {"email": "..."}.
  Map<String, String> get fieldErrors => switch (details['fields']) {
    final Map<String, dynamic> f => {
      for (final e in f.entries)
        if (e.value is String) e.key: e.value as String,
    },
    _ => const {},
  };

  @override
  String toString() => 'ApiException($status $code: $message)';
}

/// Câu trả lời thành công: `data`, và `meta` nếu server có gửi (chia trang ở việc 10).
typedef ApiReply = ({dynamic data, Map<String, dynamic>? meta});

class ApiClient {
  ApiClient({
    required http.Client httpClient,
    required this.store,
    DateTime Function()? now,
    this.baseUrl = apiBaseUrl,
    this.liveConnector,
    this.shop,
  }) : _http = httpClient,
       _now = now ?? DateTime.now;

  final http.Client _http;

  /// Chỗ cất phiên trên máy.
  final SessionStore store;
  final DateTime Function() _now;
  final String baseUrl;

  /// Đường dẫn của quán đang xem (header X-Shop). Trống: server tự biết theo tài khoản.
  final String? shop;

  /// Nối kênh báo tin trực tiếp (WebSocket). Bỏ trống: không có kênh (test, bản web) — màn chỉ Tải lại bằng tay.
  final LiveConnector? liveConnector;

  Session? _session;
  Future<Session?>? _refreshing;

  /// Gọi khi phiên hết hẳn (vé dài bị từ chối): app quay về màn đăng nhập.
  void Function()? onSessionExpired;

  Session? get session => _session;

  /// Nạp phiên đã cất trên máy (lúc mở app).
  Future<Session?> restoreSession() async => _session = await store.read();

  /// Cất phiên mới (sau khi đăng nhập).
  Future<void> setSession(Session session) async {
    _session = session;
    await store.save(session);
  }

  /// Xóa phiên trên máy (đăng xuất, phiên hết).
  Future<void> clearSession() async {
    _session = null;
    await store.clear();
  }

  Future<dynamic> get(String path) => send('GET', path);
  Future<dynamic> post(String path, [Object? body]) =>
      send('POST', path, body: body);
  Future<dynamic> delete(String path) => send('DELETE', path);

  /// GET trả cả `data` lẫn `meta` (thông tin trang, chỉ việc 10 có; docs/api.md mục Phân trang).
  Future<ApiReply> getWithMeta(String path) => sendFull('GET', path);

  /// Gọi một việc, trả về phần `data`. Lỗi thì ném [ApiException].
  /// [withSession] = false cho các việc đăng nhập (xin mã, nhập mã, đổi vé, đăng xuất): không kèm vé, không tự đổi vé.
  Future<dynamic> send(
    String method,
    String path, {
    Object? body,
    bool withSession = true,
  }) async =>
      (await sendFull(method, path, body: body, withSession: withSession)).data;

  /// Như [send] nhưng trả cả `meta`.
  Future<ApiReply> sendFull(
    String method,
    String path, {
    Object? body,
    bool withSession = true,
  }) async {
    if (!withSession) return _call(method, path, body, null);

    var session = _session;
    if (session != null && session.accessExpired(_now())) {
      session = await _refresh(session);
    }
    try {
      return await _call(method, path, body, session?.accessToken);
    } on ApiException catch (e) {
      if (e.status != 401 || session == null) rethrow;
      // Vé ngắn bị từ chối (hết hạn sớm, đồng hồ máy lệch...): đổi vé rồi gọi lại đúng một lần.
      final fresh = await _refresh(session);
      if (fresh == null) rethrow;
      return _call(method, path, body, fresh.accessToken);
    }
  }

  /// Vé ngắn còn hạn để mở kênh WebSocket (kênh không tự đổi vé như [send]).
  /// [force] = true khi server vừa từ chối vé (401, hoặc đóng kênh 4401). Chưa đăng nhập / phiên hết: null.
  /// Mất mạng lúc đổi vé: ném [ApiException.network].
  Future<String?> freshAccessToken({bool force = false}) async {
    final session = _session;
    if (session == null) return null;
    if (!force && !session.accessExpired(_now())) return session.accessToken;
    return (await _refresh(session))?.accessToken;
  }

  /// Đổi vé, một lần một lúc: ai gọi trong lúc đang đổi thì chờ chung kết quả.
  Future<Session?> _refresh(Session stale) {
    // Lần đổi trước đã xong và đã có vé mới hơn: dùng luôn, không đổi lại.
    final current = _session;
    if (current != null && current.refreshToken != stale.refreshToken) {
      return Future.value(current);
    }
    return _refreshing ??= _doRefresh(stale)
        .whenComplete(() => _refreshing = null);
  }

  Future<Session?> _doRefresh(Session stale) async {
    try {
      final data = (await _call('POST', '/auth/refresh', {
        'refresh_token': stale.refreshToken,
      }, null)).data;
      if (data case {
        'access_token': final String access,
        'access_expires_at': final String expiresAt,
        'refresh_token': final String refresh,
      }) {
        final expires = DateTime.tryParse(expiresAt);
        if (expires != null) {
          final next = stale.withTokens(
            accessToken: access,
            accessExpiresAt: expires,
            refreshToken: refresh,
          );
          await setSession(next);
          return next;
        }
      }
      throw const ApiException.network();
    } on ApiException catch (e) {
      if (e.isNetwork) rethrow; // mất mạng: giữ phiên, lần sau đổi tiếp
      // Vé dài sai / hết hạn / đã thu hồi (401 REFRESH_INVALID): phiên hết hẳn.
      await clearSession();
      onSessionExpired?.call();
      return null;
    }
  }

  Future<ApiReply> _call(
    String method,
    String path,
    Object? body,
    String? accessToken,
  ) async {
    final request = http.Request(method, Uri.parse('$baseUrl$path'))
      ..headers['accept'] = 'application/json';
    if (shop != null) request.headers['x-shop'] = shop!;
    if (accessToken != null) {
      request.headers['authorization'] = 'Bearer $accessToken';
    }
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    final Object? json;
    try {
      response = await http.Response.fromStream(
        await _http.send(request).timeout(apiTimeout),
      ).timeout(apiTimeout);
      json = jsonDecode(utf8.decode(response.bodyBytes));
    } on ApiException {
      rethrow;
    } catch (_) {
      // Mất mạng, quá giờ chờ, hoặc server trả không phải JSON.
      throw const ApiException.network();
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (json case {'data': final data}) {
        return (
          data: data,
          meta: switch (json) {
            {'meta': final Map<String, dynamic> m} => m,
            _ => null,
          },
        );
      }
      throw const ApiException.network();
    }
    if (json case {
      'error': {'code': final String code, 'message': final String message},
    }) {
      final details = switch (json) {
        {'error': {'details': final Map<String, dynamic> d}} => d,
        _ => const <String, dynamic>{},
      };
      throw ApiException(
        status: response.statusCode,
        code: code,
        message: message,
        details: details,
      );
    }
    throw const ApiException.network();
  }
}
