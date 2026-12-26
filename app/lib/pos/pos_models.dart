// Dữ liệu màn bán tại quầy: thực đơn (GET /pos/menu) và giỏ hàng.
// Tiền trên giỏ chỉ để xem; server tính lại khi tạo đơn và số của server mới là số thật.
import 'dart:math';

import 'package:flutter/foundation.dart';

int _int(Object? v) => int.parse('$v');

class PosCategory {
  PosCategory(Map<String, dynamic> j) : id = _int(j['id']), name = j['name'];
  final int id;
  final String name;
}

class PosProduct {
  PosProduct(Map<String, dynamic> j)
    : id = _int(j['id']),
      categoryId = _int(j['category_id']),
      name = j['name'],
      price = j['price'],
      imageUrl = j['image_url'],
      hidden = j['is_hidden'] == true,
      soldOut = j['sold_out'] == true,
      dailyLimit = j['daily_limit'],
      remaining = j['remaining'];
  final bool soldOut; // hết trong hôm nay
  final int? dailyLimit; // số suất mỗi ngày, null: không giới hạn
  final int? remaining; // còn lại hôm nay, server tính
  bool get unavailable => soldOut || remaining == 0;
  final int id;
  final int categoryId;
  final String name;
  final int price;
  final String? imageUrl;
  final bool hidden;
}

class PosTopping {
  PosTopping(Map<String, dynamic> j)
    : id = _int(j['id']),
      name = j['name'],
      price = j['price'],
      hidden = j['is_hidden'] == true;
  final int id;
  final String name;
  final int price;
  final bool hidden;
}

class PosMenu {
  PosMenu(Map<String, dynamic> j)
    : categories = [for (final c in j['categories']) PosCategory(c)],
      products = [for (final p in j['products']) PosProduct(p)],
      toppings = [for (final t in j['toppings']) PosTopping(t)],
      discountCodes = [for (final d in j['discounts'] ?? []) '${d['code']}'],
      qrImageUrl = j['qr_image_url'];
  final String? qrImageUrl;
  final List<PosCategory> categories;
  final List<PosProduct> products;
  final List<PosTopping> toppings;

  /// Mã giảm giá đang bật, để chạm chọn.
  final List<String> discountCodes;
}

/// Ghi chú hay dùng, chạm một lần là chọn.
const quickNotes = ['Không hành', 'Ít cơm', 'Không mỡ hành', 'Nước mắm riêng'];

class CartLine {
  CartLine(this.product);
  final PosProduct product;
  int quantity = 1;
  final Map<PosTopping, int> toppings = {};
  final Set<String> notes = {};

  int get unitPrice =>
      toppings.entries.fold(product.price, (s, e) => s + e.key.price * e.value);
  int get total => unitPrice * quantity;
  bool get plain => toppings.isEmpty && notes.isEmpty;

  String get description => [
    for (final e in toppings.entries) '${e.key.name} ×${e.value}',
    ...notes,
  ].join(', ');

  Map<String, Object> toJson() => {
    'product_id': product.id,
    'quantity': quantity,
    'toppings': [
      for (final e in toppings.entries) {'id': e.key.id, 'quantity': e.value},
    ],
    if (notes.isNotEmpty) 'note': notes.join(', '),
  };
}

class PosCart extends ChangeNotifier {
  final List<CartLine> lines = [];

  /// Mã giảm giá đang chọn; số tiền giảm do server tính.
  String? discountCode;

  Map<String, Object> toJson() => {
    'items': [for (final l in lines) l.toJson()],
    'discount_code': ?discountCode,
  };
  String _requestId = _newId();

  /// Giữ nguyên khi gửi lại cùng một giỏ (mạng chậm không tạo hai đơn); giỏ đổi thì đổi mã.
  String get requestId => _requestId;

  int get total => lines.fold(0, (s, l) => s + l.total);
  int get count => lines.fold(0, (s, l) => s + l.quantity);

  static String _newId() {
    final r = Random.secure();
    return List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  /// Chạm món: cộng vào dòng chưa có topping / ghi chú, không thì thêm dòng mới.
  void add(PosProduct product) {
    for (final l in lines) {
      if (l.product.id == product.id && l.plain && l.quantity < 100) {
        l.quantity++;
        return changed();
      }
    }
    lines.add(CartLine(product));
    changed();
  }

  /// Trang khách: mỗi lần chọn là một dòng mới, để topping không dính sang phần đã chọn trước.
  CartLine addLine(PosProduct product) {
    final line = CartLine(product);
    lines.add(line);
    changed();
    return line;
  }

  void setQuantity(CartLine line, int quantity) {
    if (quantity <= 0) {
      lines.remove(line);
    } else {
      line.quantity = min(quantity, 100);
    }
    changed();
  }

  void clear() {
    lines.clear();
    discountCode = null;
    changed();
  }

  void changed() {
    _requestId = _newId();
    notifyListeners();
  }
}
