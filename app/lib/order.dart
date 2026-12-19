// Đặt đơn mang đi (việc 9, POST /orders) và giờ mở cửa (việc 21, GET /shop).
// - App KHÔNG gửi giá hay tổng tiền: chỉ món, tùy chọn, số lượng, giờ lấy, cách trả, mã giảm giá, ghi chú.
// - Bấm lại không ra hai đơn: mỗi "giỏ" (món + giờ lấy + cách trả + mã + ghi chú) có một `request_id`;
//   gửi lại cùng giỏ thì dùng lại mã cũ, server trả đúng đơn cũ (docs/api.md "Đặt đơn và tạm tính").
// - Giờ lấy tính theo giờ Việt Nam (UTC+7, không đổi giờ theo mùa), gửi dạng ISO 8601 có "+07:00".
import 'dart:convert';
import 'dart:math';

import 'api_client.dart';
import 'cart.dart';

/// Độ dài tối đa của ghi chú (server: `MAX_NOTE_LENGTH`, tính sau khi bỏ khoảng trắng hai đầu).
const int maxNoteLength = 200;

/// Giờ Việt Nam lệch UTC 7 tiếng.
const Duration _vnOffset = Duration(hours: 7);

/// Giờ mở cửa, tính bằng phút trong ngày.
class ShopHours {
  const ShopHours(this.openMinutes, this.closeMinutes);

  /// 6:30 – 21:00 theo docs/use-case.md, dùng khi chưa hỏi được server.
  static const fallback = ShopHours(6 * 60 + 30, 21 * 60);

  final int openMinutes;
  final int closeMinutes;

  String get label => '${hhmm(openMinutes)} – ${hhmm(closeMinutes)}';

  static int? _parse(Object? v) => v is String ? parseHhmm(v) : null;
}

/// "07:30" → 450 phút; sai dạng hoặc giờ không có thật → null.
int? parseHhmm(String text) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(text.trim());
  if (m == null) return null;
  final h = int.parse(m[1]!);
  final min = int.parse(m[2]!);
  if (h > 23 || min > 59) return null;
  return h * 60 + min;
}

/// 450 → "07:30".
String hhmm(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';

/// Việc 21: giờ mở cửa. Server chưa có việc này (docs/api.md, mục Phân quyền) hoặc lỗi → 6:30 – 21:00.
Future<ShopHours> fetchShopHours(ApiClient api) async {
  try {
    final data = await api.get('/shop');
    final open = ShopHours._parse(data is Map ? data['open_time'] : null);
    final close = ShopHours._parse(data is Map ? data['close_time'] : null);
    if (open != null && close != null && open < close) {
      return ShopHours(open, close);
    }
  } on ApiException {
    // Dùng giờ mặc định bên dưới.
  }
  return ShopHours.fallback;
}

/// Bây giờ theo giờ Việt Nam (đồng hồ "UTC" đã cộng 7 tiếng).
DateTime vnNow(DateTime now) => now.toUtc().add(_vnOffset);

/// Kiểm ô giờ lấy (hôm nay, giờ Việt Nam). Đúng → null; sai → câu tiếng Việt hiện dưới ô.
String? pickupError(String text, DateTime now, ShopHours hours) {
  if (text.trim().isEmpty) return 'Bạn chọn giờ lấy nhé';
  final minutes = parseHhmm(text);
  if (minutes == null) return 'Giờ lấy theo dạng 07:30';
  if (minutes < hours.openMinutes || minutes > hours.closeMinutes) {
    return 'Quán mở ${hours.label}, bạn chọn giờ trong khoảng này nhé';
  }
  final vn = vnNow(now);
  if (minutes <= vn.hour * 60 + vn.minute) {
    return 'Giờ lấy phải sau bây giờ (${hhmm(vn.hour * 60 + vn.minute)})';
  }
  return null;
}

/// "07:30" của hôm nay (giờ Việt Nam) → "2026-12-19T07:30:00+07:00".
String pickupIso(String text, DateTime now) {
  final vn = vnNow(now);
  final minutes = parseHhmm(text)!;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${vn.year}-${two(vn.month)}-${two(vn.day)}T${hhmm(minutes)}:00+07:00';
}

/// Giờ lấy gợi ý: mốc 15 phút gần nhất sau bây giờ ít nhất 15 phút, trong giờ mở cửa. Hết giờ hôm nay → null.
String? suggestedPickup(DateTime now, ShopHours hours) {
  final vn = vnNow(now);
  var m = ((vn.hour * 60 + vn.minute + 15 + 14) ~/ 15) * 15;
  if (m < hours.openMinutes) m = hours.openMinutes;
  return m > hours.closeMinutes ? null : hhmm(m);
}

/// Câu lỗi ghi chú; đúng → null.
String? noteError(String text) => text.trim().length > maxNoteLength
    ? 'Ghi chú tối đa $maxNoteLength ký tự'
    : null;

enum PaymentMethod {
  cash('cash', 'Tiền mặt tại quầy'),
  vietqr('vietqr', 'Chuyển khoản VietQR');

  const PaymentMethod(this.code, this.label);
  final String code;
  final String label;
}

/// Mã yêu cầu ngẫu nhiên dạng UUID v4 (server nhận 8–100 ký tự chữ, số, gạch ngang).
String newRequestId([Random? random]) {
  final r = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final hex = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// Nội dung một lần đặt — không có giá, không có tổng tiền.
Map<String, Object> orderBody({
  required List<CartItem> items,
  required String pickupAt,
  required PaymentMethod payment,
  String? voucherCode,
  String? note,
}) {
  final trimmed = note?.trim() ?? '';
  return {
    'items': [for (final i in items) i.toRequest()],
    'pickup_at': pickupAt,
    'payment_method': payment.code,
    'voucher_code': ?voucherCode,
    if (trimmed.isNotEmpty) 'note': trimmed,
  };
}

/// Giữ `request_id` cho đến khi giỏ đổi: bấm lại (kể cả sau khi mất mạng) gửi đúng mã cũ.
class RequestIdKeeper {
  RequestIdKeeper({String Function()? generate})
    : _generate = generate ?? newRequestId;

  final String Function() _generate;
  String? _id;
  String? _fingerprint;

  String idFor(Map<String, Object> body) {
    final fp = jsonEncode(body);
    if (_id == null || fp != _fingerprint) {
      _id = _generate();
      _fingerprint = fp;
    }
    return _id!;
  }

  /// Server báo mã đã dùng cho giỏ khác (REQUEST_ID_REUSED): lần sau tạo mã mới.
  void reset() => _id = null;
}

/// Đơn server vừa tạo (hoặc đơn cũ khi gửi lại cùng mã). Mọi số tiền do server trả.
class PlacedOrder {
  const PlacedOrder({
    required this.orderCode,
    required this.total,
    required this.paymentMethod,
    required this.pickupAt,
    this.paymentDeadline,
    this.transferContent,
  });

  final String orderCode;
  final int total;
  final String paymentMethod;
  final String pickupAt;
  final String? paymentDeadline;

  /// Nội dung chuyển khoản (VietQR), hiện = mã đơn.
  final String? transferContent;

  static PlacedOrder? fromJson(Object? json) => switch (json) {
    {
      'order_code': final String code,
      'total': final int total,
      'payment_method': final String method,
      'pickup_at': final String pickupAt,
    } =>
      PlacedOrder(
        orderCode: code,
        total: total,
        paymentMethod: method,
        pickupAt: pickupAt,
        paymentDeadline: json['payment_deadline'] as String?,
        transferContent: switch (json['vietqr']) {
          {'transfer_content': final String c} => c,
          _ => null,
        },
      ),
    _ => null,
  };
}

/// Việc 9: đặt đơn. Lỗi → ApiException (message tiếng Việt của server).
Future<PlacedOrder> placeOrder(
  ApiClient api,
  Map<String, Object> body,
  String requestId,
) async {
  final order = PlacedOrder.fromJson(
    await api.post('/orders', {'request_id': requestId, ...body}),
  );
  if (order == null) throw const ApiException.network();
  return order;
}
