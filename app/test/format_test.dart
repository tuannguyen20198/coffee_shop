import 'package:caphe_go/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formatPrice: dấu chấm hàng nghìn, cách một khoảng rồi "đ"', () {
    // Khoảng giữa số và "đ" là dấu cách không ngắt dòng (U+00A0), nhìn như dấu cách thường.
    String plain(int v) => formatPrice(v).replaceAll('\u00A0', ' ');
    expect(plain(29000), '29.000 đ');
    expect(plain(0), '0 đ');
    expect(plain(500), '500 đ');
    expect(plain(105000), '105.000 đ');
    expect(plain(1250000), '1.250.000 đ');
    expect(plain(-20000), '-20.000 đ');
    expect(formatPrice(29000), '29.000\u00A0đ');
  });
}
