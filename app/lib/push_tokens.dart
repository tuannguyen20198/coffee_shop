// Thông báo đẩy (docs/api.md mục "Thông báo đẩy"): đăng ký mã điện thoại của khách
// sau khi đăng nhập (việc 25), xóa mã khi bấm Đăng xuất (việc 26).
// Chỉ khách nhận thông báo; nhân viên / chủ quán không đăng ký.
import 'dart:async';

import 'api_client.dart';

/// Nơi lấy mã điện thoại (bản thật: Firebase Cloud Messaging ở push_firebase.dart; test: bộ giả).
abstract class PushTokenSource {
  /// `android` hoặc `ios`, gửi lên server cùng mã.
  String get platform;

  /// Hỏi quyền hiện thông báo (Android 13 trở lên hiện hộp hỏi; máy cũ hơn luôn được).
  /// true = được hiện thông báo.
  Future<bool> requestPermission();

  /// Mã hiện tại; null nếu chưa lấy được.
  Future<String?> getToken();

  /// Firebase cấp mã mới (mã cũ hết hạn, cài lại app…).
  Stream<String> get onTokenRefresh;

  /// Mã đơn của thông báo khách vừa bấm khi app đang chạy nền.
  Stream<String> get openedOrders;

  /// Mã đơn của thông báo đã mở app lúc app đóng hẳn (chỉ đọc được một lần); null nếu không có.
  Future<String?> initialOpenedOrder();
}

/// Lấy mã đơn từ `data` của thông báo "đơn sẵn sàng" (docs/api.md mục "Thông báo đẩy").
/// Thông báo loại khác hoặc thiếu mã → null.
String? orderCodeFromPushData(Map<String, dynamic> data) {
  if (data['type'] != 'order_ready') return null;
  final code = data['order_code'];
  return code is String && code.isNotEmpty ? code : null;
}

/// Thông báo app tự hiện khi đang mở trên màn hình (Firebase chỉ tự hiện khi app đóng / chạy nền).
class ForegroundNotice {
  const ForegroundNotice({
    required this.id,
    required this.title,
    required this.body,
    required this.orderCode,
  });

  /// Cùng đơn thì cùng số: báo lại thì thay thông báo cũ, không chồng thêm.
  final int id;
  final String title;
  final String body;
  final String orderCode;
}

/// Từ một thông báo Firebase nhận lúc app đang mở → thông báo cần hiện; loại khác → null.
/// Thiếu tiêu đề / nội dung thì dùng câu mặc định giống server (docs/api.md mục "Thông báo đẩy").
ForegroundNotice? foregroundNoticeFor({
  String? title,
  String? body,
  required Map<String, dynamic> data,
}) {
  final code = orderCodeFromPushData(data);
  if (code == null) return null;
  return ForegroundNotice(
    id: code.hashCode & 0x7fffffff,
    title: (title == null || title.isEmpty) ? 'CàPhê Go' : title,
    body: (body == null || body.isEmpty)
        ? 'Đơn $code của bạn đã sẵn sàng'
        : body,
    orderCode: code,
  );
}

/// Nhớ đã nhắc "bạn đã tắt thông báo" chưa, để chỉ nhắc một lần (kể cả khi mở lại app).
abstract class PushHintStore {
  Future<bool> wasShown();
  Future<void> markShown();
}

/// Bản trong bộ nhớ (test, hoặc khi két sắt của máy không dùng được).
class MemoryPushHintStore implements PushHintStore {
  bool shown = false;

  @override
  Future<bool> wasShown() async => shown;

  @override
  Future<void> markShown() async => shown = true;
}

/// Giữ mã của điện thoại này đồng bộ với server trong lúc khách đăng nhập.
class PushRegistrar {
  PushRegistrar(this.api, this.source);

  final ApiClient api;
  final PushTokenSource source;

  String? _token;
  StreamSubscription<String>? _refreshSub;

  /// Khách từ chối quyền hiện thông báo (app gắn vào để nhắc nhẹ một lần).
  void Function()? onPermissionDenied;

  // Tăng mỗi lần stop(): lần đăng ký nào bắt đầu trước khi đăng xuất thì không được ghi đè sau đó.
  int _generation = 0;

  /// Mã đang đăng ký với server (để test kiểm).
  String? get token => _token;

  /// Gọi sau khi đăng nhập / mở app đã đăng nhập. Lỗi (không cho phép, mất mạng) thì bỏ qua:
  /// không có thông báo đẩy, app vẫn chạy bình thường.
  Future<void> start() async {
    if (api.session?.user.role != 'customer') return;
    final generation = _generation;
    _cancelRefresh();
    // Xin quyền sau khi đăng nhập (không hỏi ở màn Đăng nhập).
    bool granted;
    try {
      granted = await source.requestPermission();
    } catch (_) {
      return; // Firebase chưa sẵn sàng: không có thông báo đẩy, app vẫn chạy.
    }
    if (generation != _generation) return;
    if (!granted) {
      onPermissionDenied?.call();
      return;
    }
    _refreshSub = source.onTokenRefresh.listen(_register);
    String? token;
    try {
      token = await source.getToken();
    } catch (_) {
      return; // Firebase chưa sẵn sàng.
    }
    // Đã đăng xuất trong lúc chờ Firebase.
    if (generation != _generation) return;
    if (token != null && token.isNotEmpty) await _register(token);
  }

  Future<void> _register(String token) async {
    if (api.session?.user.role != 'customer') return;
    final generation = _generation;
    try {
      await api.send(
        'PUT',
        '/me/push-tokens',
        body: {'token': token, 'platform': source.platform},
      );
      // Đăng xuất xong trước khi server trả lời.
      if (generation != _generation) return;
      _token = token;
    } on ApiException {
      // Mất mạng: lần mở app sau đăng ký lại.
    }
  }

  // Ngừng nghe mã mới. Không chờ cancel(): ngừng nghe có hiệu lực ngay, còn Future của cancel()
  // có thể thuộc vùng khác (vd stream broadcast) và làm Đăng xuất chờ mãi.
  void _cancelRefresh() {
    final sub = _refreshSub;
    _refreshSub = null;
    if (sub != null) unawaited(sub.cancel());
  }

  /// Bấm Đăng xuất: gọi **trước** việc 4, lúc vé còn dùng được. [removeOnServer] = false khi
  /// xóa tài khoản (server đã tự xóa mã). Việc 26 lỗi thì vẫn đăng xuất.
  Future<void> stop({bool removeOnServer = true}) async {
    _generation++;
    _cancelRefresh();
    final token = _token;
    _token = null;
    if (!removeOnServer || token == null || api.session == null) return;
    try {
      await api.delete('/me/push-tokens/${Uri.encodeComponent(token)}');
    } on ApiException {
      // Mất mạng: mã còn ở server; người sau đăng nhập trên máy này sẽ nhận mã đó (việc 25 chuyển chủ).
    }
  }
}
