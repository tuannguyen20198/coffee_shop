// Giỏ hàng: nằm trên điện thoại (docs/api.md, "Không có địa chỉ riêng" — UC04).
// Mỗi dòng giữ món, size, đá, đường, số lượng. App KHÔNG tự tính tiền:
// giá từng dòng, tiền giảm của mã, tổng tiền đều lấy từ việc 8 (POST /orders/quote).
import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'menu.dart';

/// Số lượng một dòng món: 1–20 (server nhận 1–20, docs/api.md việc 9).
const int minCartQuantity = 1;
const int maxCartQuantity = 20;

/// Một dòng trong giỏ.
class CartItem {
  CartItem({
    required this.productId,
    required this.productName,
    required this.options,
    required this.quantity,
  });

  final int productId;
  final String productName;

  /// Tùy chọn đã chọn theo nhóm (bánh không có nhóm nào).
  final Map<OptionGroup, MenuOption> options;
  int quantity;

  MenuOption? get size => options[OptionGroup.size];
  MenuOption? get ice => options[OptionGroup.ice];
  MenuOption? get sugar => options[OptionGroup.sugar];

  /// "Size M · Ít đá · Ít đường"; rỗng nếu món không có tùy chọn.
  String get optionsLabel => [
    if (size != null) 'Size ${size!.name}',
    if (ice != null) ice!.name,
    if (sugar != null) sugar!.name,
  ].join(' · ');

  List<int> get optionIds => [
    for (final g in OptionGroup.values)
      if (options[g] != null) options[g]!.id,
  ];

  /// Cùng món, cùng tùy chọn → cùng một dòng (server không nhận hai dòng trùng).
  bool sameAs(int product, Map<OptionGroup, MenuOption> other) =>
      productId == product &&
      OptionGroup.values.every((g) => options[g]?.id == other[g]?.id);

  /// Dạng gửi lên việc 8 / 9 — không có giá.
  Map<String, Object> toRequest() => {
    'product_id': productId,
    'option_ids': optionIds,
    'quantity': quantity,
  };
}

/// Số tiền server trả ở việc 8. App chỉ hiện, không cộng trừ gì.
class CartQuote {
  const CartQuote({
    required this.lineTotals,
    required this.subtotal,
    required this.voucherCode,
    required this.voucherDiscount,
    required this.total,
  });

  /// Thành tiền từng dòng, cùng thứ tự với giỏ đã gửi.
  final List<int> lineTotals;
  final int subtotal;
  final String? voucherCode;
  final int voucherDiscount;
  final int total;

  static CartQuote? fromJson(Object? json) {
    if (json case {
      'items': final List items,
      'subtotal': final int subtotal,
      'voucher_discount': final int voucherDiscount,
      'total': final int total,
    }) {
      final lines = [
        for (final i in items)
          if (i case {'line_total': final int t}) t,
      ];
      if (lines.length != items.length) return null;
      return CartQuote(
        lineTotals: lines,
        subtotal: subtotal,
        voucherCode: json['voucher_code'] as String?,
        voucherDiscount: voucherDiscount,
        total: total,
      );
    }
    return null;
  }
}

/// Việc 8: hỏi server tạm tính giỏ (kèm mã giảm giá nếu có). Không tạo đơn.
/// Mã sai / hết hạn → ApiException 409 VOUCHER_INVALID, `message` tiếng Việt từ server.
Future<CartQuote> fetchQuote(
  ApiClient api,
  List<CartItem> items, {
  String? voucherCode,
}) async {
  final quote = CartQuote.fromJson(
    await api.post('/orders/quote', {
      'items': [for (final i in items) i.toRequest()],
      'voucher_code': ?voucherCode,
    }),
  );
  if (quote == null) throw const ApiException.network();
  return quote;
}

/// Giỏ của phiên đang mở (sống cùng khung 4 tab; đăng xuất thì mất).
class CartController extends ChangeNotifier {
  final List<CartItem> _items = [];

  List<CartItem> get items => List.unmodifiable(_items);
  bool get isEmpty => _items.isEmpty;

  /// Tổng số ly / cái trong giỏ (hiện trên nút giỏ ở Trang chủ).
  int get count => _items.fold(0, (sum, i) => sum + i.quantity);

  /// Thêm món; trùng món và tùy chọn thì cộng vào dòng cũ (tối đa 20).
  void add(
    MenuProduct product,
    Map<OptionGroup, MenuOption> options,
    int quantity,
  ) {
    final existing = _items
        .where((i) => i.sameAs(product.id, options))
        .firstOrNull;
    if (existing != null) {
      existing.quantity = (existing.quantity + quantity).clamp(
        minCartQuantity,
        maxCartQuantity,
      );
    } else {
      _items.add(
        CartItem(
          productId: product.id,
          productName: product.name,
          options: Map.unmodifiable(options),
          quantity: quantity.clamp(minCartQuantity, maxCartQuantity),
        ),
      );
    }
    notifyListeners();
  }

  /// Đổi số lượng dòng thứ [index], giữ trong 1–20.
  void setQuantity(int index, int quantity) {
    final q = quantity.clamp(minCartQuantity, maxCartQuantity);
    if (_items[index].quantity == q) return;
    _items[index].quantity = q;
    notifyListeners();
  }

  void removeAt(int index) {
    _items.removeAt(index);
    notifyListeners();
  }

  void clear() {
    _items.clear();
    notifyListeners();
  }
}
