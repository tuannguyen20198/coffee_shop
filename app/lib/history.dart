// Lịch sử đơn (việc 10, GET /orders — có chia trang) và Đặt lại đơn cũ (UC08).
// - Mỗi đơn: ngày giờ đặt, mã đơn, số món (`item_count`), tổng tiền (server), trạng thái.
//   Việc 10 không trả tên món, nên danh sách chỉ ghi "3 món"; tên món xem ở Theo dõi đơn.
// - Đặt lại: lấy món cũ ở việc 11, so với thực đơn hiện tại ở việc 7 (docs/api.md, "Không có địa chỉ riêng").
//   Món đã hết / đã bỏ, hoặc tùy chọn cũ không còn: không bỏ vào giỏ, báo tên món. Giá mới do server tính ở việc 8, 9.
//   Việc 11 chỉ trả tên tùy chọn (không có mã), nên tùy chọn được khớp theo nhóm + tên trong món hiện tại.
import 'api_client.dart';
import 'cart.dart';
import 'menu.dart';
import 'order.dart';

/// Số đơn mỗi trang (server: 1–100, mặc định 20).
const int historyPageSize = 20;

/// Một đơn trong lịch sử (việc 10).
class OrderSummary {
  const OrderSummary({
    required this.orderCode,
    required this.status,
    required this.paymentStatus,
    required this.total,
    required this.itemCount,
    required this.createdAt,
    required this.pickupAt,
  });

  final String orderCode;
  final OrderStatus status;
  final String paymentStatus;
  final int total;

  /// Tổng số ly / cái của đơn.
  final int itemCount;
  final DateTime createdAt;
  final DateTime pickupAt;

  static OrderSummary? fromJson(Object? json) {
    if (json case {
      'order_code': final String code,
      'status': final String rawStatus,
      'payment_status': final String paymentStatus,
      'total': final int total,
      'item_count': final int itemCount,
      'created_at': final String rawCreated,
      'pickup_at': final String rawPickup,
    }) {
      final status = OrderStatus.fromCode(rawStatus);
      final created = DateTime.tryParse(rawCreated);
      final pickup = DateTime.tryParse(rawPickup);
      if (status == null || created == null || pickup == null) return null;
      return OrderSummary(
        orderCode: code,
        status: status,
        paymentStatus: paymentStatus,
        total: total,
        itemCount: itemCount,
        createdAt: created,
        pickupAt: pickup,
      );
    }
    return null;
  }
}

/// Một trang lịch sử.
class OrderPage {
  const OrderPage({
    required this.orders,
    required this.page,
    required this.hasNext,
  });

  final List<OrderSummary> orders;
  final int page;
  final bool hasNext;
}

/// Việc 10: một trang đơn của chính mình, mới nhất trước.
Future<OrderPage> fetchOrderHistory(
  ApiClient api, {
  int page = 1,
  int perPage = historyPageSize,
}) async {
  final reply = await api.getWithMeta('/orders?page=$page&per_page=$perPage');
  final list = reply.data;
  if (list is! List) throw const ApiException.network();
  final meta = reply.meta;
  return OrderPage(
    orders: [for (final o in list) ?OrderSummary.fromJson(o)],
    page: meta?['page'] as int? ?? page,
    // Server cũ không gửi meta: coi như chỉ có một trang.
    hasNext: meta?['has_next'] as bool? ?? false,
  );
}

/// "19/12/2026 07:55" theo giờ Việt Nam.
String vnDateTime(DateTime t) {
  final vn = vnNow(t);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(vn.day)}/${two(vn.month)}/${vn.year} ${vnClock(t)}';
}

/// Kết quả so đơn cũ với thực đơn hiện tại.
class ReorderPlan {
  const ReorderPlan({required this.lines, required this.unavailable});

  /// Dòng bỏ được vào giỏ.
  final List<
    ({MenuProduct product, Map<OptionGroup, MenuOption> options, int quantity})
  >
  lines;

  /// Tên món không bỏ được (đã hết, đã bỏ, tùy chọn cũ không còn), không lặp.
  final List<String> unavailable;
}

/// Hàm thuần: món cũ nào còn đặt lại được, với đúng size / đá / đường.
/// - Món không có trong thực đơn (việc 7 không trả món tạm ẩn) → không còn bán.
/// - Tùy chọn cũ không còn (đổi tên, tạm hết) → không bỏ vào giỏ, tránh đổi ý khách.
/// - Món nay có thêm nhóm tùy chọn mà đơn cũ không có → dùng mức mặc định; không có mặc định → không bỏ vào.
ReorderPlan planReorder(List<OrderLine> lines, List<MenuCategory> menu) {
  final products = {
    for (final c in menu)
      for (final p in c.products) p.id: p,
  };
  final ok =
      <
        ({
          MenuProduct product,
          Map<OptionGroup, MenuOption> options,
          int quantity,
        })
      >[];
  final unavailable = <String>{};
  for (final line in lines) {
    final product = products[line.productId];
    if (product == null) {
      unavailable.add(line.productName);
      continue;
    }
    final chosen = <OptionGroup, MenuOption>{};
    var fits = true;
    for (final g in OptionGroup.values) {
      final available = product.options[g]!;
      if (available.isEmpty) continue;
      final oldName = line.options[g.key];
      final match = oldName == null
          ? available.where((o) => o.isDefault).firstOrNull
          : available.where((o) => o.name == oldName).firstOrNull;
      if (match == null) {
        fits = false;
        break;
      }
      chosen[g] = match;
    }
    if (fits) {
      ok.add((product: product, options: chosen, quantity: line.quantity));
    } else {
      unavailable.add(line.productName);
    }
  }
  return ReorderPlan(lines: ok, unavailable: unavailable.toList());
}

/// Đặt lại (UC08): tải đơn cũ (việc 11) và thực đơn (việc 7) cùng lúc, bỏ món còn bán vào giỏ.
Future<ReorderPlan> reorder(
  ApiClient api,
  String orderCode,
  CartController cart,
) async {
  // Gọi hai việc cùng lúc. ignore(): nếu tải đơn hỏng trước thì lỗi của thực đơn không thành lỗi "chưa xử lý".
  final menuFuture = fetchMenu(api)..ignore();
  final order = await fetchOrder(api, orderCode);
  final menu = await menuFuture;
  final plan = planReorder(order.items, menu);
  for (final l in plan.lines) {
    cart.add(l.product, l.options, l.quantity);
  }
  return plan;
}
