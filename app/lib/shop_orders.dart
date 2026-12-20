// Đơn của quán (màn của nhân viên): danh sách đơn chưa giao (việc 24, GET /staff/orders)
// và nút chuyển sang trạng thái kế tiếp: placed → preparing → ready (việc 22), ready → picked_up (việc 14).
// Ai được gọi là việc của server (khách gọi → 403); app chỉ ẩn màn với khách cho gọn.
import 'api_client.dart';
import 'order.dart';

/// Vai trò thấy màn "Đơn của quán": nhân viên, chủ quán (chủ quán làm được mọi việc của nhân viên).
bool canSeeShopOrders(String? role) => role == 'staff' || role == 'owner';

/// Một dòng món trong đơn của quán (việc 24 không có tiền).
class ShopOrderLine {
  const ShopOrderLine({
    required this.productName,
    required this.optionsLabel,
    required this.quantity,
  });

  final String productName;

  /// Ví dụ "Size M · Ít đá · Ít đường"; món không có tùy chọn: chuỗi rỗng.
  final String optionsLabel;
  final int quantity;

  /// "Cà phê muối · Size M · Ít đá · Ít đường × 2".
  String get label {
    final name = optionsLabel.isEmpty
        ? productName
        : '$productName · $optionsLabel';
    return '$name × $quantity';
  }

  static ShopOrderLine? fromJson(Object? json) {
    if (json case {
      'product_name': final String name,
      'quantity': final int quantity,
    }) {
      final options = [
        for (final o in (json['options'] as List?) ?? const [])
          if (o case {'group': final String g, 'name': final String n})
            g == 'size' ? 'Size $n' : n,
      ];
      return ShopOrderLine(
        productName: name,
        optionsLabel: options.join(' · '),
        quantity: quantity,
      );
    }
    return null;
  }
}

/// Bước kế tiếp nhân viên bấm được cho một đơn.
enum ShopAction {
  startPreparing('Bắt đầu pha', OrderStatus.preparing),
  markReady('Xong', OrderStatus.ready),
  handOver('Đã giao', OrderStatus.pickedUp);

  const ShopAction(this.label, this.to);
  final String label;
  final OrderStatus to;
}

/// Một đơn chưa giao (việc 24).
class ShopOrder {
  const ShopOrder({
    required this.orderCode,
    required this.status,
    required this.paymentStatus,
    required this.pickupAt,
    required this.items,
    this.note,
  });

  final String orderCode;
  final OrderStatus status;

  /// `not_required` (tiền mặt) · `unpaid` · `paid` — server suy ra.
  final String paymentStatus;
  final DateTime pickupAt;
  final List<ShopOrderLine> items;
  final String? note;

  /// Đơn VietQR chưa trả: server chặn pha / giao (PAYMENT_PENDING), nên khóa nút.
  bool get waitingPayment => paymentStatus == 'unpaid';

  /// Bước kế tiếp theo docs/api.md mục "Trạng thái đơn": đã đặt → đang pha → xong → đã nhận.
  ShopAction? get nextAction => switch (status) {
    OrderStatus.placed => ShopAction.startPreparing,
    OrderStatus.preparing => ShopAction.markReady,
    OrderStatus.ready => ShopAction.handOver,
    OrderStatus.pickedUp || OrderStatus.cancelled => null,
  };

  ShopOrder withStatus(OrderStatus next) => ShopOrder(
    orderCode: orderCode,
    status: next,
    paymentStatus: paymentStatus,
    pickupAt: pickupAt,
    items: items,
    note: note,
  );

  static ShopOrder? fromJson(Object? json) {
    if (json case {
      'order_code': final String code,
      'status': final String rawStatus,
      'payment_status': final String paymentStatus,
      'pickup_at': final String rawPickup,
      'items': final List<Object?> rawItems,
    }) {
      final status = OrderStatus.fromCode(rawStatus);
      final pickup = DateTime.tryParse(rawPickup);
      if (status == null || pickup == null) return null;
      return ShopOrder(
        orderCode: code,
        status: status,
        paymentStatus: paymentStatus,
        pickupAt: pickup,
        items: [for (final i in rawItems) ?ShopOrderLine.fromJson(i)],
        note: switch (json['note']) {
          final String n when n.trim().isNotEmpty => n,
          _ => null,
        },
      );
    }
    return null;
  }
}

/// Việc 24: mọi đơn chưa giao, giờ lấy sớm nhất trước (thứ tự do server xếp).
Future<List<ShopOrder>> fetchShopOrders(ApiClient api) async {
  final data = await api.get('/staff/orders');
  if (data is! List) throw const ApiException.network();
  return [for (final o in data) ?ShopOrder.fromJson(o)];
}

/// Bấm nút: gọi việc 22 (đang pha / xong) hoặc việc 14 (giao ở quầy).
/// Trả trạng thái mới server trả về; lỗi (409 PAYMENT_PENDING, STATUS_TRANSITION_INVALID…) ném [ApiException].
Future<OrderStatus> advanceShopOrder(
  ApiClient api,
  ShopAction action,
  String orderCode,
) async {
  final code = Uri.encodeComponent(orderCode);
  final data = switch (action) {
    ShopAction.handOver => await api.post('/orders/$code/pickup', const {}),
    _ => await api.post('/orders/$code/status', {'status': action.to.code}),
  };
  final status = data is Map ? OrderStatus.fromCode(data['status']) : null;
  if (status == null) throw const ApiException.network();
  return status;
}
