import 'package:flutter/foundation.dart';

/// Một món trong menu.
class Product {
  const Product({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.emoji,
    required this.category,
  });

  final String id;
  final String name;
  final String description;
  final int price; // đơn vị: đồng
  final String emoji;
  final String category;
}

/// Một dòng trong giỏ hàng: món + số lượng.
class CartItem {
  CartItem(this.product, [this.quantity = 1]);

  final Product product;
  int quantity;

  int get total => product.price * quantity;
}

/// Giỏ hàng. Khi thay đổi sẽ báo cho giao diện vẽ lại (notifyListeners).
class Cart extends ChangeNotifier {
  final Map<String, CartItem> _items = {};

  List<CartItem> get items => List.unmodifiable(_items.values);
  bool get isEmpty => _items.isEmpty;
  int get totalQuantity => _items.values.fold(0, (sum, i) => sum + i.quantity);
  int get totalPrice => _items.values.fold(0, (sum, i) => sum + i.total);
  int quantityOf(Product p) => _items[p.id]?.quantity ?? 0;

  void add(Product p) {
    _items.update(
      p.id,
      (item) => item..quantity += 1,
      ifAbsent: () => CartItem(p),
    );
    notifyListeners();
  }

  void decrease(Product p) {
    final item = _items[p.id];
    if (item == null) return;
    if (item.quantity > 1) {
      item.quantity -= 1;
    } else {
      _items.remove(p.id);
    }
    notifyListeners();
  }

  void remove(Product p) {
    _items.remove(p.id);
    notifyListeners();
  }

  void clear() {
    _items.clear();
    notifyListeners();
  }
}

/// 35000 -> "35.000đ"
String formatPrice(int value) {
  final digits = value.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return '$bufferđ';
}
