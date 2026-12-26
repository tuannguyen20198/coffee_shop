// Màn bán tại quầy. Màn rộng (máy tính, máy tính bảng ngang): danh mục | món | giỏ.
// Màn hẹp (điện thoại): danh mục ở trên, món ở giữa, nút mở giỏ ở dưới.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../auth_controller.dart';
import '../models.dart';
import 'dashboard_screen.dart';
import 'menu_admin_screen.dart';
import 'orders_screen.dart';
import 'pos_models.dart';
import 'settings_screen.dart';
import 'stock_screen.dart';

/// Một mục trên thanh tiêu đề (biểu tượng ở màn rộng, dòng trong menu ở điện thoại).
class _Action {
  const _Action(this.key, this.label, this.icon, this.run);
  final String key;
  final String label;
  final IconData icon;
  final VoidCallback run;
}

class PosScreen extends StatefulWidget {
  const PosScreen({super.key, required this.auth});
  final AuthController auth;

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final _cart = PosCart();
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
      final menu = PosMenu(await widget.auth.api.get('/pos/menu'));
      if (mounted) setState(() => _menu = menu);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  bool get _isOwner => widget.auth.user?.role == 'owner';

  Future<void> _open(Widget screen) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    if (mounted) await _load(); // giá / món có thể đã đổi
  }

  List<_Action> get _menuActions => [
    if (_isOwner) ...[
      _Action(
        'pos_dashboard',
        'Doanh thu',
        Icons.bar_chart,
        () => _open(DashboardScreen(api: widget.auth.api)),
      ),
      _Action(
        'pos_stock',
        'Kho và lợi nhuận',
        Icons.inventory_2,
        () => _open(StockScreen(api: widget.auth.api)),
      ),
      _Action(
        'pos_menu_admin',
        'Quản lý thực đơn',
        Icons.restaurant_menu,
        () => _open(MenuAdminScreen(api: widget.auth.api)),
      ),
      _Action(
        'pos_settings',
        'Cài đặt',
        Icons.settings,
        () => _open(SettingsScreen(api: widget.auth.api)),
      ),
    ],
    _Action('pos_reload', 'Tải lại thực đơn', Icons.refresh, _load),
    _Action('pos_logout', 'Đăng xuất', Icons.logout, widget.auth.logout),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      appBar: AppBar(
        title: const Text('TÁM TÁM BỒNG'),
        actions: [
          IconButton(
            key: const Key('pos_orders'),
            tooltip: 'Đơn hàng',
            onPressed: () =>
                _open(OrdersScreen(api: widget.auth.api, canCancel: _isOwner)),
            icon: const Icon(Icons.receipt_long),
          ),
          // Màn hẹp: gom vào một nút ⋮ để tên quán còn chỗ hiện.
          if (wide)
            for (final a in _menuActions)
              IconButton(
                key: Key(a.key),
                tooltip: a.label,
                onPressed: a.run,
                icon: Icon(a.icon),
              )
          else
            PopupMenuButton<_Action>(
              key: const Key('pos_more'),
              tooltip: 'Thêm',
              onSelected: (a) => a.run(),
              itemBuilder: (_) => [
                for (final a in _menuActions)
                  PopupMenuItem(
                    key: Key(a.key),
                    value: a,
                    child: ListTile(
                      leading: Icon(a.icon),
                      title: Text(a.label),
                    ),
                  ),
              ],
            ),
        ],
      ),
      body: SafeArea(child: _body(wide)),
    );
  }

  Widget _body(bool wide) {
    final menu = _menu;
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: _load, child: const Text('Thử lại')),
          ],
        ),
      );
    }
    if (menu == null) return const Center(child: CircularProgressIndicator());

    Widget category(int? id, String name) => Padding(
      padding: const EdgeInsets.all(4),
      child: ChoiceChip(
        label: SizedBox(width: wide ? 148 : null, child: Text(name)),
        labelPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        selected: _categoryId == id,
        onSelected: (_) => setState(() => _categoryId = id),
      ),
    );
    final categories = [
      category(null, 'Tất cả'),
      for (final c in menu.categories) category(c.id, c.name),
    ];
    final products = [
      for (final p in menu.products)
        if (!p.hidden && (_categoryId == null || p.categoryId == _categoryId))
          p,
    ];
    final grid = products.isEmpty
        ? const Center(child: Text('Chưa có món'))
        : GridView.builder(
            padding: const EdgeInsets.all(8),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220,
              mainAxisExtent: 190,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: products.length,
            itemBuilder: (_, i) => _ProductTile(products[i], _cart.add),
          );
    final cart = _CartPanel(
      cart: _cart,
      toppings: menu.toppings,
      discountCodes: menu.discountCodes,
      qrImageUrl: menu.qrImageUrl,
      api: widget.auth.api,
    );

    if (wide) {
      return Row(
        children: [
          SizedBox(width: 200, child: ListView(children: categories)),
          const VerticalDivider(width: 1),
          Expanded(child: grid),
          const VerticalDivider(width: 1),
          SizedBox(width: 360, child: cart),
        ],
      );
    }
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: categories),
        ),
        Expanded(child: grid),
        Padding(
          padding: const EdgeInsets.all(8),
          child: ListenableBuilder(
            listenable: _cart,
            builder: (context, _) => SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('pos_open_cart'),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (_) => cart,
                ),
                child: Text(
                  'Giỏ (${_cart.count}) · ${formatPrice(_cart.total)}',
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile(this.product, this.onAdd);
  final PosProduct product;
  final void Function(PosProduct) onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const noImage = Center(child: Icon(Icons.rice_bowl, size: 48));
    final url = product.imageUrl;
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        key: Key('pos_product_${product.id}'),
        onTap: () => onAdd(product),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: url == null
                  ? noImage
                  : Image.network(
                      url,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => noImage,
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(
                    formatPrice(product.price),
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CartPanel extends StatelessWidget {
  const _CartPanel({
    required this.cart,
    required this.toppings,
    required this.api,
    required this.discountCodes,
    required this.qrImageUrl,
  });
  final String? qrImageUrl;
  final List<String> discountCodes;
  final PosCart cart;
  final List<PosTopping> toppings;
  final ApiClient api;

  Future<void> _pay(BuildContext context, {bool transfer = false}) async {
    var total = cart.total;
    // Có mã giảm giá hoặc chuyển khoản: hỏi server số phải thu trước khi nhận tiền.
    if (transfer || cart.discountCode != null) {
      try {
        total = (await api.post('/pos/quote', cart.toJson()))['total'];
      } on ApiException catch (e) {
        if (!context.mounted) return;
        cart.discountCode = null;
        cart.changed();
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Chưa thu được tiền'),
            content: Text(e.message),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Đã hiểu'),
              ),
            ],
          ),
        );
        return;
      }
    }
    if (!context.mounted) return;
    final order = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => transfer
          ? _TransferDialog(
              cart: cart,
              api: api,
              total: total,
              qrImageUrl: qrImageUrl,
            )
          : _CashDialog(cart: cart, api: api, total: total),
    );
    if (order == null || !context.mounted) return;
    cart.clear();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Đã thu tiền · ${order['order_code']}'),
        content: Text(
          'Tổng ${formatPrice(order['total'])}\n'
          '${order['payment_method'] == 'vietqr' ? 'Đã nhận chuyển khoản' : 'Tiền thừa ${formatPrice(order['change'])}'}',
          key: const Key('pos_change'),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Khách tiếp theo'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: cart,
      builder: (context, _) => Column(
        children: [
          Expanded(
            child: cart.lines.isEmpty
                ? const Center(child: Text('Chạm vào món để thêm'))
                : ListView(
                    children: [
                      for (final (i, line) in cart.lines.indexed)
                        ListTile(
                          key: Key('pos_line_$i'),
                          title: Text(line.product.name),
                          subtitle: Text(
                            [
                              formatPrice(line.total),
                              if (!line.plain) line.description,
                              'Chạm để thêm topping',
                            ].join('\n'),
                          ),
                          onTap: () => showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            builder: (_) => _LineSheet(cart, line, toppings),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Bớt',
                                onPressed: () =>
                                    cart.setQuantity(line, line.quantity - 1),
                                icon: const Icon(Icons.remove_circle_outline),
                              ),
                              Text(
                                '${line.quantity}',
                                style: theme.textTheme.titleLarge,
                              ),
                              IconButton(
                                tooltip: 'Thêm',
                                onPressed: () =>
                                    cart.setQuantity(line, line.quantity + 1),
                                icon: const Icon(Icons.add_circle_outline),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Tổng: ${formatPrice(cart.total)}',
                  key: const Key('pos_total'),
                  style: theme.textTheme.headlineSmall,
                ),
                if (discountCodes.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final code in discountCodes)
                        FilterChip(
                          key: Key('discount_$code'),
                          label: Text(code),
                          selected: cart.discountCode == code,
                          onSelected: (on) {
                            cart.discountCode = on ? code : null;
                            cart.changed();
                          },
                        ),
                    ],
                  ),
                if (cart.discountCode != null)
                  const Text('Số tiền giảm hiện khi bấm thu tiền.'),
                const SizedBox(height: 8),
                FilledButton(
                  key: const Key('pos_pay_cash'),
                  onPressed: cart.lines.isEmpty ? null : () => _pay(context),
                  child: const Text('Tiền mặt'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  key: const Key('pos_pay_transfer'),
                  onPressed: cart.lines.isEmpty
                      ? null
                      : () => _pay(context, transfer: true),
                  child: const Text('Chuyển khoản'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Topping, số lượng và ghi chú của một dòng.
class _LineSheet extends StatelessWidget {
  const _LineSheet(this.cart, this.line, this.toppings);
  final PosCart cart;
  final CartLine line;
  final List<PosTopping> toppings;

  void _set(PosTopping t, int quantity) {
    if (quantity <= 0) {
      line.toppings.remove(t);
    } else if (quantity <= 20) {
      line.toppings[t] = quantity;
    }
    cart.changed();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: cart,
    builder: (context, _) => ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(16),
      children: [
        Text(line.product.name, style: Theme.of(context).textTheme.titleLarge),
        for (final t in toppings)
          if (!t.hidden)
            ListTile(
              key: Key('pos_topping_${t.id}'),
              title: Text(t.name),
              subtitle: Text(t.price == 0 ? 'Miễn phí' : formatPrice(t.price)),
              onTap: () => _set(t, (line.toppings[t] ?? 0) + 1),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Bớt ${t.name}',
                    onPressed: () => _set(t, (line.toppings[t] ?? 0) - 1),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text('${line.toppings[t] ?? 0}'),
                  IconButton(
                    tooltip: 'Thêm ${t.name}',
                    onPressed: () => _set(t, (line.toppings[t] ?? 0) + 1),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ),
        Wrap(
          spacing: 8,
          children: [
            for (final note in quickNotes)
              FilterChip(
                label: Text(note),
                selected: line.notes.contains(note),
                onSelected: (on) {
                  on ? line.notes.add(note) : line.notes.remove(note);
                  cart.changed();
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('pos_line_done'),
          onPressed: () => Navigator.pop(context),
          child: Text('Xong · ${formatPrice(line.total)}'),
        ),
      ],
    ),
  );
}

/// Chọn số tiền khách đưa; chạm một nút là tạo đơn luôn.
class _CashDialog extends StatefulWidget {
  const _CashDialog({
    required this.cart,
    required this.api,
    required this.total,
  });
  final int total;
  final PosCart cart;
  final ApiClient api;

  @override
  State<_CashDialog> createState() => _CashDialogState();
}

class _CashDialogState extends State<_CashDialog> {
  final _other = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  Future<void> _submit(int cash) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final order = await widget.api.post('/pos/orders', {
        'request_id': widget.cart.requestId,
        ...widget.cart.toJson(),
        'cash_received': cash,
      });
      if (mounted) Navigator.pop(context, order as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.total;
    final discount = widget.cart.total - total;
    return AlertDialog(
      title: Text(
        'Thu ${formatPrice(total)}'
        '${discount > 0 ? ' (đã giảm ${formatPrice(discount)})' : ''}',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  key: const Key('pos_cash_exact'),
                  onPressed: _busy ? null : () => _submit(total),
                  child: const Text('Đưa đúng tiền'),
                ),
                for (final bill in const [50000, 100000, 200000, 500000])
                  if (bill > total)
                    FilledButton.tonal(
                      key: Key('pos_cash_$bill'),
                      onPressed: _busy ? null : () => _submit(bill),
                      child: Text(formatPrice(bill)),
                    ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _other,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Số tiền khác'),
              onSubmitted: (v) {
                final cash = int.tryParse(v.replaceAll('.', ''));
                if (cash == null || cash < total) {
                  setState(() => _error = 'Tiền khách đưa chưa đủ.');
                } else {
                  _submit(cash);
                }
              },
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (_busy) const LinearProgressIndicator(),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Quay lại'),
        ),
      ],
    );
  }
}

/// Khách quét QR của quán để chuyển khoản. App chưa nối ngân hàng nên người bán
/// phải tự thấy tiền vào rồi mới bấm xác nhận.
class _TransferDialog extends StatefulWidget {
  const _TransferDialog({
    required this.cart,
    required this.api,
    required this.total,
    required this.qrImageUrl,
  });
  final String? qrImageUrl;
  final int total;
  final PosCart cart;
  final ApiClient api;

  @override
  State<_TransferDialog> createState() => _TransferDialogState();
}

class _TransferDialogState extends State<_TransferDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _confirm() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final order = await widget.api.post('/pos/orders', {
        'request_id': widget.cart.requestId,
        ...widget.cart.toJson(),
        'payment_method': 'vietqr',
        'transfer_amount': widget.total,
      });
      if (mounted) Navigator.pop(context, order as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Chuyển khoản'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              formatPrice(widget.total),
              key: const Key('pos_transfer_total'),
              style: theme.textTheme.headlineMedium,
            ),
            if (widget.qrImageUrl != null)
              Image.network(
                widget.qrImageUrl!,
                key: const Key('pos_qr'),
                width: 240,
                height: 240,
                // Bản web: máy chủ ảnh không cho tải chéo trang thì hiện bằng thẻ <img>.
                webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                errorBuilder: (_, _, _) =>
                    const Text('Không tải được ảnh QR, dùng mã in ở quầy.'),
              ),
            const SizedBox(height: 12),
            const Text(
              'Khách quét mã QR của quán. Chỉ bấm "Đã nhận tiền" khi app ngân '
              'hàng báo tiền đã vào, không tin ảnh chụp màn hình.',
              textAlign: TextAlign.center,
            ),
            if (_error != null)
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            if (_busy) const LinearProgressIndicator(),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Quay lại'),
        ),
        FilledButton(
          key: const Key('pos_transfer_confirm'),
          onPressed: _busy ? null : _confirm,
          child: const Text('Đã nhận tiền'),
        ),
      ],
    );
  }
}
