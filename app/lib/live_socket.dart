// Lớp vỏ quanh kết nối WebSocket của kênh báo tin (docs/api.md mục "Báo tin trực tiếp").
// Tách ra để test thay bằng kênh giả, và để bản web (không có dart:io) vẫn dựng được: ở web không có kênh.
import 'live_socket_stub.dart'
    if (dart.library.io) 'live_socket_io.dart'
    as platform;

/// Một kết nối đang mở: tin server gửi xuống, mã đóng khi kênh đóng.
abstract class LiveSocket {
  /// Tin chữ server gửi xuống; xong (done) khi kênh đóng hoặc đứt.
  Stream<String> get messages;

  /// Mã đóng kênh server gửi (ví dụ 4401 = vé hết hạn); null nếu đứt không báo.
  int? get closeCode;

  Future<void> close();
}

/// Server từ chối ngay lúc bắt tay (401 / 403 / 404…), trả HTTP thường thay vì mở kênh.
class LiveRejected implements Exception {
  const LiveRejected(this.status);
  final int status;

  @override
  String toString() => 'LiveRejected($status)';
}

/// Mở kênh tới [uri] với vé ngắn [accessToken]. Lỗi mạng ném lỗi bất kỳ; bị từ chối ném [LiveRejected].
typedef LiveConnector = Future<LiveSocket> Function(
  Uri uri,
  String accessToken,
);

/// Bộ nối thật của nền tảng đang chạy; null ở web (chưa hỗ trợ).
const LiveConnector? platformLiveConnector = platform.platformLiveConnector;
