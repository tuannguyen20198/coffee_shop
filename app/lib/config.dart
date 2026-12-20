// Cấu hình kết nối máy chủ API, đặt lúc build theo nơi chạy — không sửa code khi đổi máy chủ.
//
// Địa chỉ API đọc từ biến API_BASE_URL, truyền vào lúc build bằng file trong app/env/:
//   flutter run -d emulator-5554 --dart-define-from-file=env/dev.json     (máy ảo Android)
//   flutter build apk --dart-define-from-file=env/prod.json               (máy chủ thật, bài 7.4)
// app/env/ chỉ chứa địa chỉ công khai, KHÔNG để bí mật (mật khẩu, khóa, token) vào đó:
// mọi thứ build vào app đều đọc ngược ra được.

/// Bản build phát hành (`flutter build …`), giống `kReleaseMode` của Flutter.
const bool _isRelease = bool.fromEnvironment('dart.vm.product');

/// Có truyền API_BASE_URL lúc build hay không.
const bool _hasApiBaseUrl = bool.hasEnvironment('API_BASE_URL');

/// Địa chỉ dùng khi chạy thử mà không truyền file env: máy ảo iOS dùng chung mạng
/// với máy Mac, nên `localhost` chính là máy đang chạy server (`flutter run -d "iPhone 17 Pro"`).
/// Bản phát hành không bao giờ rơi về địa chỉ này.
const String _devFallback = 'http://localhost:3000/api/v1';

/// Địa chỉ gốc của API (vd `http://10.0.2.2:3000/api/v1`).
const String apiBaseUrl = _hasApiBaseUrl
    ? String.fromEnvironment('API_BASE_URL')
    : (_isRelease ? '' : _devFallback);

/// Câu báo lỗi nếu địa chỉ API không dùng được; `null` là ổn.
/// Hàm thuần để test; [main] gọi với [apiBaseUrl] trước khi mở app.
String? apiBaseUrlProblem(String value) {
  final text = value.trim();
  if (text.isEmpty) {
    return 'Chưa đặt địa chỉ máy chủ (API_BASE_URL). '
        'Điền vào app/env/prod.json rồi build lại với '
        '--dart-define-from-file=env/prod.json.';
  }
  final uri = Uri.tryParse(text);
  if (uri == null ||
      !(uri.isScheme('http') || uri.isScheme('https')) ||
      uri.host.isEmpty) {
    return 'Địa chỉ máy chủ (API_BASE_URL) phải bắt đầu bằng http:// hoặc https://, '
        'vd http://10.0.2.2:3000/api/v1.';
  }
  return null;
}

/// Thời gian chờ tối đa cho một lần gọi máy chủ.
const Duration apiTimeout = Duration(seconds: 5);
