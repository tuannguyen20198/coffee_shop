// Thực đơn: đọc dữ liệu server trả ở việc 7 (GET /menu) và việc 23 (GET /menu/products/{id}).
import 'api_client.dart';

/// Một tùy chọn của món (size, đá, đường).
class MenuOption {
  const MenuOption({
    required this.id,
    required this.name,
    required this.priceDelta,
    required this.isDefault,
  });

  final int id;
  final String name;

  /// Tiền cộng thêm (đồng) do server trả, ví dụ size L +10.000 đ.
  final int priceDelta;
  final bool isDefault;

  static MenuOption? fromJson(Object? json) => switch (json) {
    {
      'id': final int id,
      'name': final String name,
      'price_delta': final int delta,
      'is_default': final bool isDefault,
    } =>
      MenuOption(id: id, name: name, priceDelta: delta, isDefault: isDefault),
    _ => null,
  };
}

/// Ba nhóm tùy chọn, theo thứ tự hiện trên màn.
enum OptionGroup {
  size('size', 'Size'),
  ice('ice', 'Mức đá'),
  sugar('sugar', 'Mức đường');

  const OptionGroup(this.key, this.label);
  final String key;
  final String label;
}

/// Một món. Ở việc 7 không có [categoryName]; ở việc 23 có thêm [categoryName] và [isAvailable].
class MenuProduct {
  const MenuProduct({
    required this.id,
    required this.name,
    required this.description,
    required this.imageUrl,
    required this.price,
    required this.options,
    this.isAvailable = true,
    this.categoryName,
  });

  final int id;
  final String name;
  final String? description;
  final String? imageUrl;

  /// Giá size M (đồng) do server trả.
  final int price;
  final Map<OptionGroup, List<MenuOption>> options;

  /// false = món tạm hết (server trả `is_available: false` ở việc 23).
  final bool isAvailable;
  final String? categoryName;

  static MenuProduct? fromJson(Object? json) {
    if (json case {
      'id': final int id,
      'name': final String name,
      'price': final int price,
      'options': final Map<String, dynamic> rawOptions,
    }) {
      final options = <OptionGroup, List<MenuOption>>{
        for (final g in OptionGroup.values)
          g: [
            for (final o in (rawOptions[g.key] as List?) ?? const [])
              ?MenuOption.fromJson(o),
          ],
      };
      return MenuProduct(
        id: id,
        name: name,
        description: json['description'] as String?,
        imageUrl: json['image_url'] as String?,
        price: price,
        options: options,
        isAvailable: json['is_available'] as bool? ?? true,
        categoryName: switch (json['category']) {
          {'name': final String n} => n,
          _ => null,
        },
      );
    }
    return null;
  }
}

class MenuCategory {
  const MenuCategory({
    required this.id,
    required this.name,
    required this.products,
  });

  final int id;
  final String name;
  final List<MenuProduct> products;
}

/// Việc 7: cả thực đơn (món tạm hết không có). Dữ liệu sai hình dạng thì bỏ qua món / nhóm đó.
Future<List<MenuCategory>> fetchMenu(ApiClient api) async {
  final data = await api.get('/menu');
  final raw = switch (data) {
    {'categories': final List list} => list,
    _ => const [],
  };
  return [
    for (final c in raw)
      if (c case {
        'id': final int id,
        'name': final String name,
        'products': final List products,
      })
        MenuCategory(
          id: id,
          name: name,
          products: [for (final p in products) ?MenuProduct.fromJson(p)],
        ),
  ].where((c) => c.products.isNotEmpty).toList();
}

/// Việc 23: một món (kể cả món tạm hết). Không có món → ApiException 404 PRODUCT_NOT_FOUND.
Future<MenuProduct> fetchProduct(ApiClient api, int id) async {
  final product = MenuProduct.fromJson(await api.get('/menu/products/$id'));
  if (product == null) throw const ApiException.network();
  return product;
}

/// Giá hiện trên nút "Thêm vào giỏ" — CHỈ ĐỂ XEM cho khách biết trước.
/// Không gửi lên server, không dùng để tính tiền: tiền thật do server tính khi tạm tính / đặt đơn (việc 8, 9).
int previewPrice(
  MenuProduct product,
  Iterable<MenuOption> chosen,
  int quantity,
) =>
    (product.price + chosen.fold<int>(0, (sum, o) => sum + o.priceDelta)) *
    quantity;
