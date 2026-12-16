// Cấu hình kết nối máy chủ API.

/// Địa chỉ gốc của API.
///
/// Mặc định `http://localhost:3000/api/v1` cho máy ảo iOS: máy ảo iOS dùng
/// chung mạng với máy Mac, nên `localhost` chính là máy đang chạy server —
/// `flutter run` không cần thêm cờ nào.
/// Thiết bị khác thì truyền cờ, không cần sửa code:
/// - Máy ảo Android: `--dart-define=API_BASE_URL=http://10.0.2.2:3000/api/v1`
/// - Điện thoại thật: `--dart-define=API_BASE_URL=http://<IP-Wi-Fi-của-Mac>:3000/api/v1`
const String apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://localhost:3000/api/v1',
);

/// Thời gian chờ tối đa cho một lần gọi máy chủ.
const Duration apiTimeout = Duration(seconds: 5);
