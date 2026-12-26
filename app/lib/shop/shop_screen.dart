// Trang khách: giờ mở cửa, danh sách món, chọn topping. Không cần đăng nhập.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';
import '../pos/pos_models.dart';
import '../pos/product_widgets.dart';
import 'checkout_screen.dart';
import 'my_orders_screen.dart';
import 'order_store.dart';

class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key, required this.api, required this.store});
  final ApiClient api;
  final OrderStore store;

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  final _cart = PosCart();
  Map<String, dynamic>? _data;
  PosMenu? _menu;
  String? _error;
  int? _categoryId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _cart.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final Map<String, dynamic> data = await widget.api.get('/shop/menu');
      if (mounted) {
        setState(() {
          _data = data;
          _menu = PosMenu(data);
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _choose(PosProduct product) async {
    final line = _cart.addLine(product);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => LineSheet(_cart, line, _menu!.toppings),
    );
  }

  Future<void> _checkout() async {
    await _load(); // giờ lấy còn chọn được thay đổi theo thời gian
    if (!mounted || _error != null) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CheckoutScreen(
          api: widget.api,
          store: widget.store,
          cart: _cart,
          toppings: _menu!.toppings,
          slots: [for (final s in _data!['pickup_slots']) '$s'],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('TÁM TÁM BỒNG'),
      actions: [
        TextButton.icon(
          key: const Key('shop_my_orders'),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) =>
                  MyOrdersScreen(api: widget.api, store: widget.store),
            ),
          ),
          icon: const Icon(Icons.receipt_long),
          label: const Text('Đơn của tôi'),
        ),
      ],
    ),
    body: SafeArea(child: _body()),
  );

  Widget _body() {
    if (_error != null) {
      return Center(
        child: TextButton(onPressed: _load, child: Text('$_error Thử lại')),
      );
    }
    final menu = _menu;
    if (menu == null) return const Center(child: CircularProgressIndicator());
    final data = _data!;
    final open = data['accepting_online'] == true;
    final products = [
      for (final p in menu.products)
        if (_categoryId == null || p.categoryId == _categoryId) p,
    ];
    Widget chip(int? id, String name) => Padding(
      padding: const EdgeInsets.all(4),
      child: ChoiceChip(
        label: Text(name),
        selected: _categoryId == id,
        onSelected: (_) => setState(() => _categoryId = id),
      ),
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            'Mở cửa ${data['open_time']}–${data['close_time']} · '
            '${open ? 'Đang nhận đơn, lấy tại quán' : 'Hiện không nhận đơn online'}',
            key: const Key('shop_status'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              chip(null, 'Tất cả'),
              for (final c in menu.categories) chip(c.id, c.name),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(8),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220,
              mainAxisExtent: 190,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: products.length,
            // Đang đóng: vẫn xem được món và giá, không thêm vào giỏ.
            itemBuilder: (_, i) =>
                ProductTile(products[i], open ? _choose : (_) {}),
          ),
        ),
        ListenableBuilder(
          listenable: _cart,
          builder: (context, _) => _cart.lines.isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.all(8),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const Key('shop_cart'),
                      onPressed: _checkout,
                      child: Text(
                        'Giỏ hàng (${_cart.count}) · ${formatPrice(_cart.total)}',
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
