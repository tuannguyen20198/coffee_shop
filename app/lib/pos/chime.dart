// Chuông báo đơn mới. Bản web phát tiếng bằng trình duyệt; app cài trên điện
// thoại chỉ rung (phát tiếng cần thêm gói).
import 'chime_stub.dart' if (dart.library.js_interop) 'chime_web.dart' as impl;

/// Người đứng quầy tắt được; tải lại trang thì bật lại.
bool chimeOn = true;

/// Đổi được trong test.
void Function() playChime = impl.play;

void ring() {
  if (chimeOn) playChime();
}

/// Trình duyệt chỉ cho phát tiếng sau khi người dùng đã chạm vào trang:
/// gọi ở lần chạm đầu tiên.
void unlockChime() => impl.unlock();
