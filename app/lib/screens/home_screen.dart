// Màn 3 — Trang chủ (UC03). Theo docs/dac-ta/man-hinh.md mục 3, hình phác docs/wireframe/trang-chu.html.
// Lưới món từ GET /menu (việc 7), chia theo nhóm. 4 trạng thái: đang tải, có món, trống, lỗi (Thử lại).
// Chạm một món → Chi tiết món. Giá là giá size M do server trả, app chỉ hiện.
// Nút giỏ trên thanh tiêu đề (kèm số món) → màn Giỏ hàng.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../cart.dart';
import '../menu.dart';
import '../widgets.dart';
import 'cart_screen.dart';
import 'product_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.api, required this.cart});

  static const String title = 'Trang chủ';

  /// Mọi lần gọi server đi qua đây (kèm vé, tự đổi vé).
  final ApiClient api;

  /// Giỏ hàng (trên máy) — Chi tiết món thêm vào, nút giỏ mở ra.
  final CartController cart;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<MenuCategory>? _menu;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final menu = await fetchMenu(widget.api);
      if (!mounted) return;
      setState(() {
        _menu = menu;
        _loading = false;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  void _open(MenuProduct product) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ProductDetailScreen(
        api: widget.api,
        cart: widget.cart,
        productId: product.id,
        name: product.name,
      ),
    ),
  );

  void _openCart() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => CartScreen(api: widget.api, cart: widget.cart),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (_loading && _menu == null) {
      body = const Center(
        key: Key('menu_loading'),
        child: CircularProgressIndicator(),
      );
    } else if (_failed && _menu == null) {
      body = ErrorView(message: 'Không tải được thực đơn', onRetry: _load);
    } else if (_menu!.isEmpty) {
      body = EmptyView(
        key: const Key('menu_empty'),
        message: 'Quán chưa có món nào đang bán',
        icon: Icons.local_cafe_outlined,
        actionLabel: 'Tải lại',
        onAction: _load,
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: _MenuGrid(menu: _menu!, onOpen: _open),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text(HomeScreen.title),
        actions: [
          ListenableBuilder(
            listenable: widget.cart,
            builder: (context, _) {
              final count = widget.cart.count;
              return IconButton(
                key: const Key('cart_button'),
                tooltip: 'Giỏ hàng',
                onPressed: _openCart,
                icon: Badge(
                  isLabelVisible: count > 0,
                  label: Text('$count', key: const Key('cart_count')),
                  child: const Icon(Icons.shopping_bag_outlined),
                ),
              );
            },
          ),
        ],
      ),
      body: body,
    );
  }
}

class _MenuGrid extends StatelessWidget {
  const _MenuGrid({required this.menu, required this.onOpen});

  final List<MenuCategory> menu;
  final ValueChanged<MenuProduct> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CustomScrollView(
      key: const Key('menu_grid'),
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        for (final c in menu) ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            sliver: SliverToBoxAdapter(
              child: Text(c.name, style: theme.textTheme.titleMedium),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 220,
                mainAxisExtent: 220,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              delegate: SliverChildListDelegate([
                for (final p in c.products)
                  ProductCard(
                    key: Key('product_${p.id}'),
                    name: p.name,
                    price: p.price,
                    imageUrl: p.imageUrl,
                    onTap: () => onOpen(p),
                  ),
              ]),
            ),
          ),
        ],
        const SliverPadding(padding: EdgeInsets.only(bottom: 16)),
      ],
    );
  }
}
