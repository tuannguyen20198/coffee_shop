// Định dạng dữ liệu hiển thị. App không tự tính tiền: số tiền luôn do server trả về,
// ở đây chỉ đổi số nguyên đồng thành chữ để hiện.

/// Dấu cách không ngắt dòng: "29.000" và "đ" luôn nằm cùng một dòng.
const String _nbsp = '\u00A0';

/// 29000 → "29.000 đ" (giữa số và "đ" là dấu cách không ngắt dòng).
String formatPrice(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer(value < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return '$buffer$_nbspđ';
}
