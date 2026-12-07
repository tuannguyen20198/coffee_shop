// Cấu hình kết nối máy chủ API.

/// Địa chỉ gốc của API.
///
/// Mặc định `http://10.0.2.2:3000/api/v1`: trong máy ảo Android, 10.0.2.2 là
/// địa chỉ trỏ về chính máy tính đang chạy server — nên `flutter run` không cần
/// thêm cờ nào. Muốn đổi mà không sửa code:
/// `flutter run --dart-define=API_BASE_URL=http://<địa-chỉ>:3000/api/v1`
const String apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://10.0.2.2:3000/api/v1',
);

/// Thời gian chờ tối đa cho một lần gọi máy chủ.
const Duration apiTimeout = Duration(seconds: 5);
