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
  const ShopScreen({
    super.key,
    required this.api,
    required this.store,
    this.name = '',
    this.logoUrl,
    this.tableToken,
  });
  final ApiClient api;
  final OrderStore store;
  final String name;
  final String? logoUrl;

  /// Khách quét mã ở bàn: gọi món ăn tại quán, không chọn giờ lấy.
  final String? tableToken;

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  final _cart = PosCart();
  Map<String, dynamic>? _data;
  PosMenu? _menu;
  String? _error;
  int? _categoryId;

  String? _tableName;
  String? _tableError;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.tableToken != null) _loadTable();
  }

  Future<void> _loadTable() async {
    try {
      final data = await widget.api.get('/shop/table/${widget.tableToken}');
      if (mounted) setState(() => _tableName = '${data['name']}');
    } on ApiException catch (e) {
      if (mounted) setState(() => _tableError = e.message);
    }
  }

  Future<void> _orderAtTable() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sending = true);
    try {
      await widget.api.post('/shop/table/${widget.tableToken}/orders', {
        'request_id': _cart.requestId,
        'items': _cart.toJson()['items'],
      });
      if (!mounted) return;
      _cart.clear();
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Đã gửi món'),
          content: const Text('Nhân viên sẽ xác nhận rồi bếp làm.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Đóng'),
            ),
          ],
        ),
      );
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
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
          delivery: _data!['delivery'],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.logoUrl != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Image.network(
                widget.logoUrl!,
                width: 32,
                height: 32,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          Flexible(child: Text(widget.name)),
        ],
      ),
      actions: [
        TextButton.icon(
          key: const Key('shop_my_orders'),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.onPrimary,
          ),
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
    final atTable = widget.tableToken != null;
    // Khách ngồi tại bàn gọi được cả khi quán tắt nhận đơn online.
    final open = atTable
        ? _tableName != null
        : data['accepting_online'] == true;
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
        if (atTable)
          ListTile(
            key: const Key('table_banner'),
            leading: const Icon(Icons.table_restaurant),
            title: Text(
              _tableError ?? (_tableName == null ? '…' : 'Gọi món $_tableName'),
            ),
          )
        else
          _Header(
            hours: '${data['open_time']}–${data['close_time']}',
            open: open,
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
                      onPressed: atTable
                          ? (_sending ? null : _orderAtTable)
                          : _checkout,
                      child: Text(
                        '${atTable ? 'Gọi món' : 'Giỏ hàng'} (${_cart.count})'
                        ' · ${formatPrice(_cart.total)}',
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.hours, required this.open});
  final String hours;
  final bool open;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cơm tấm nóng, đặt trước, đến là lấy',
            style: theme.textTheme.titleMedium?.copyWith(
              color: colors.onPrimary,
            ),
          ),
          const SizedBox(height: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              color: open
                  ? colors.secondaryContainer
                  : colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                'Mở cửa $hours · '
                '${open ? 'Đang nhận đơn' : 'Hiện không nhận đơn online'}',
                key: const Key('shop_status'),
                style: theme.textTheme.labelLarge,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
