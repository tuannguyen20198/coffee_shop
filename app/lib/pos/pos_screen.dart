// Màn bán tại quầy. Màn rộng (máy tính, máy tính bảng ngang): danh mục | món | giỏ.
// Màn hẹp (điện thoại): danh mục ở trên, món ở giữa, nút mở giỏ ở dưới; thanh
// điều hướng dưới cùng chuyển giữa Bán, Bàn, Online, Bếp, Đơn hàng.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../auth_controller.dart';
import '../models.dart';
import 'activity_screen.dart';
import 'attendance_screen.dart';
import 'chime.dart';
import 'customers_screen.dart';
import 'dashboard_screen.dart';
import 'debtor_dialog.dart';
import 'debts_screen.dart';
import 'kitchen_screen.dart';
import 'loyalty_button.dart';
import 'menu_admin_screen.dart';
import 'orders_screen.dart';
import 'platform_screen.dart';
import 'service_screen.dart';
import 'online_orders_screen.dart';
import 'pos_live.dart';
import 'pos_models.dart';
import 'product_widgets.dart';
import 'settings_screen.dart';
import 'shop_profile_screen.dart';
import 'shift_screen.dart';
import 'stock_screen.dart';
import 'suppliers_screen.dart';
import 'tables_screen.dart';

/// Một mục trên thanh tiêu đề (biểu tượng ở màn rộng, dòng trong menu ở điện thoại).
class _Action {
  const _Action(this.key, this.label, this.icon, this.run);
  final String key;
  final String label;
  final IconData icon;
  final VoidCallback run;
}

class PosScreen extends StatefulWidget {
  const PosScreen({super.key, required this.auth, this.live});
  final AuthController auth;
  final PosConnector? live;

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final _cart = PosCart();
  PosMenu? _menu;
  String? _error;
  int? _categoryId;
  int _newOnline = 0; // đơn online chưa ai nhận
  int _asking = 0; // bàn gọi món bằng QR đang chờ nhận
  int _tab = 0; // mục đang chọn ở thanh dưới (chỉ màn hẹp)
  Timer? _timer;
  PosLive? _live;

  @override
  void initState() {
    super.initState();
    _load();
    _checkOnline();
    // Server báo thì hỏi ngay; hỏi định kỳ chỉ để dự phòng khi đứt kênh.
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _checkOnline());
    posChanges.addListener(_checkOnline);
    final connector = widget.live;
    if (connector != null) {
      _live = PosLive(widget.auth.api, connector)..start();
    }
  }

  /// Khách ở bàn gọi món: chuông, báo và đánh số trên mục Bàn.
  Future<void> _checkTables() async {
    if (!_can('tables')) return;
    try {
      final data = await widget.auth.api.get('/pos/table-requests');
      if (!mounted || data is! List) return;
      if (data.length > _asking) {
        ring();
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Có bàn gọi món')));
      }
      if (data.length != _asking) setState(() => _asking = data.length);
    } on ApiException {
      // Mất mạng: lần sau hỏi lại.
    }
  }

  Future<void> _checkOnline() async {
    unawaited(_checkTables());
    try {
      final data = await widget.auth.api.get('/pos/online-orders');
      if (!mounted || data is! List) return;
      final count = data.where((o) => o['progress'] == 'new').length;
      final more = count > _newOnline;
      if (more) {
        ring();
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Có đơn online mới')));
      }
      setState(() => _newOnline = count);
      if (more) await _load(); // đơn online cũng giữ suất
    } on ApiException {
      // Mất mạng: lần sau hỏi lại.
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    posChanges.removeListener(_checkOnline);
    _live?.stop();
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

  /// Báo hết món trong ngày, hoặc bán lại món đã báo hết.
  Future<void> _toggleSoldOut(PosProduct p) async {
    final messenger = ScaffoldMessenger.of(context);
    if (p.soldOutPart != null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${p.name} đang hết ${p.soldOutPart}. Bán lại món đó trước.',
          ),
        ),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(p.soldOut ? 'Bán lại ${p.name}?' : 'Hết ${p.name}?'),
        content: Text(
          p.soldOut
              ? 'Món sẽ hiện lại ở quầy và trang khách.'
              : 'Quầy và trang khách ngừng bán món này tới hết hôm nay.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            key: const Key('sold_out_confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(p.soldOut ? 'Bán lại' : 'Báo hết'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.auth.api.post('/pos/products/${p.id}/sold-out', {
        'sold_out': !p.soldOut,
      });
      await _load();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  bool get _isOwner => widget.auth.user?.role == 'owner';

  /// Ẩn nút theo quyền; server mới là nơi chặn. Chưa tải xong thì chưa hiện.
  bool _can(String permission) =>
      _isOwner || (_menu?.permissions.contains(permission) ?? false);

  /// Mục ở thanh dưới: chờ tải xong mới bỏ bớt, để thanh không nhảy.
  bool _tabAllowed(String permission) => _menu == null || _can(permission);

  Future<void> _open(Widget screen) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    if (mounted) await _load(); // giá / món có thể đã đổi
  }

  Widget _kitchen() => KitchenScreen(api: widget.auth.api);
  Widget _onlineOrders() => OnlineOrdersScreen(api: widget.auth.api);
  Widget _orders() =>
      OrdersScreen(api: widget.auth.api, canCancel: _can('cancel_order'));
  Widget _tables(PosMenu menu) => TablesScreen(
    api: widget.auth.api,
    menu: menu,
    isOwner: _can('settings'), // thêm, đổi tên, ẩn bàn
    canRemoveServed: _can('remove_served'),
  );

  List<_Action> get _menuActions => [
    _Action(
      'pos_attendance',
      'Chấm công',
      Icons.schedule,
      () => _open(AttendanceScreen(api: widget.auth.api, isOwner: _isOwner)),
    ),
    if (_can('debt_collect'))
      _Action(
        'pos_debts',
        'Sổ nợ',
        Icons.menu_book,
        () => _open(DebtsScreen(api: widget.auth.api)),
      ),
    if (_can('shift'))
      _Action(
        'pos_shift',
        'Chốt ca',
        Icons.point_of_sale,
        () => _open(ShiftScreen(api: widget.auth.api, isOwner: _isOwner)),
      ),
    if (_can('reports'))
      _Action(
        'pos_dashboard',
        'Doanh thu',
        Icons.bar_chart,
        () => _open(DashboardScreen(api: widget.auth.api)),
      ),
    if (_can('customers'))
      _Action(
        'pos_customers',
        'Khách hàng',
        Icons.people,
        () => _open(CustomersScreen(api: widget.auth.api)),
      ),
    if (_can('stock'))
      _Action(
        'pos_stock',
        'Kho và lợi nhuận',
        Icons.inventory_2,
        () => _open(StockScreen(api: widget.auth.api)),
      ),
    if (_can('stock'))
      _Action(
        'pos_suppliers',
        'Nhập hàng',
        Icons.local_shipping,
        () => _open(SuppliersScreen(api: widget.auth.api)),
      ),
    if (_can('menu'))
      _Action(
        'pos_menu_admin',
        'Quản lý thực đơn',
        Icons.restaurant_menu,
        () => _open(MenuAdminScreen(api: widget.auth.api, isOwner: _isOwner)),
      ),
    if (_isOwner)
      _Action(
        'pos_activity',
        'Nhật ký hoạt động',
        Icons.history,
        () => _open(ActivityScreen(api: widget.auth.api)),
      ),
    if (_can('settings'))
      _Action(
        'pos_shop_profile',
        'Hồ sơ quán',
        Icons.storefront,
        () => _open(ShopProfileScreen(api: widget.auth.api)),
      ),
    if (_can('settings'))
      _Action(
        'pos_settings',
        'Cài đặt',
        Icons.settings,
        () => _open(SettingsScreen(api: widget.auth.api)),
      ),
    if (_can('settings'))
      _Action(
        'pos_service',
        'Gói và hỗ trợ',
        Icons.support_agent,
        () => _open(ServiceScreen(api: widget.auth.api)),
      ),
    if (_menu?.superAdmin == true)
      _Action(
        'pos_platform',
        'Quản trị nền tảng',
        Icons.admin_panel_settings,
        () => _open(PlatformScreen(api: widget.auth.api)),
      ),
    _Action(
      'pos_chime',
      chimeOn ? 'Tắt chuông báo' : 'Bật chuông báo',
      chimeOn ? Icons.notifications_active : Icons.notifications_off,
      () {
        setState(() => chimeOn = !chimeOn);
        ring(); // bật lại thì nghe thử ngay
      },
    ),
    _Action('pos_reload', 'Tải lại thực đơn', Icons.refresh, _load),
    _Action('pos_logout', 'Đăng xuất', Icons.logout, widget.auth.logout),
  ];

  void _selectTab(int tab) {
    setState(() => _tab = tab);
    _checkOnline();
    if (tab == 0) _load(); // món có thể vừa hết, mã giảm giá vừa hết lượt
  }

  Widget get _onlineIcon => Badge(
    isLabelVisible: _newOnline > 0,
    label: Text('$_newOnline'),
    child: const Icon(Icons.delivery_dining),
  );

  @override
  Widget build(BuildContext context) =>
      Listener(onPointerDown: (_) => unlockChime(), child: _layout(context));

  Widget _layout(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    if (wide) return _sellScreen(wide);

    final menu = _menu;
    // Chỉ dựng mục đang chọn, để các màn khác không hỏi server ngầm.
    final body = switch (_tab) {
      1 when menu != null => _tables(menu),
      2 => _onlineOrders(),
      3 => _kitchen(),
      4 => _orders(),
      _ => _sellScreen(wide),
    };
    // Mã mục (như `_tab`) của những mục được phép.
    final tabs = [
      0,
      if (_tabAllowed('tables')) 1,
      if (_tabAllowed('online')) 2,
      if (_tabAllowed('kitchen')) 3,
      4,
    ];
    return PopScope(
      canPop: _tab == 0,
      // Nút quay lại của Android: về mục Bán thay vì thoát app.
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _selectTab(0);
      },
      child: Scaffold(
        body: body,
        bottomNavigationBar: NavigationBar(
          selectedIndex: tabs.contains(_tab) ? tabs.indexOf(_tab) : 0,
          onDestinationSelected: (i) => _selectTab(tabs[i]),
          destinations: [
            for (final tab in tabs)
              switch (tab) {
                0 => const NavigationDestination(
                  key: Key('pos_sell'),
                  icon: Icon(Icons.storefront),
                  label: 'Bán',
                ),
                1 => NavigationDestination(
                  key: const Key('pos_tables'),
                  icon: Badge(
                    isLabelVisible: _asking > 0,
                    label: Text('$_asking'),
                    child: const Icon(Icons.table_restaurant),
                  ),
                  label: 'Bàn',
                ),
                2 => NavigationDestination(
                  key: const Key('pos_online'),
                  icon: _onlineIcon,
                  label: 'Online',
                ),
                3 => const NavigationDestination(
                  key: Key('pos_kitchen'),
                  icon: Icon(Icons.soup_kitchen),
                  label: 'Bếp',
                ),
                _ => const NavigationDestination(
                  key: Key('pos_orders'),
                  icon: Icon(Icons.receipt_long),
                  label: 'Đơn hàng',
                ),
              },
          ],
        ),
      ),
    );
  }

  Widget _sellScreen(bool wide) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_menu?.shopName ?? ''),
        actions: [
          // Màn rộng: đủ chỗ nên để hết lên thanh tiêu đề. Màn hẹp: các màn hay
          // dùng nằm ở thanh dưới, phần còn lại gom vào nút ⋮.
          if (wide) ...[
            if (_tabAllowed('tables'))
              IconButton(
                key: const Key('pos_tables'),
                tooltip: 'Bàn',
                // Không khóa nút lúc đang tải thực đơn, để khỏi nhấp nháy mờ.
                onPressed: () {
                  final menu = _menu;
                  if (menu != null) _open(_tables(menu));
                },
                icon: const Icon(Icons.table_restaurant),
              ),
            if (_tabAllowed('online'))
              IconButton(
                key: const Key('pos_online'),
                tooltip: 'Đơn online',
                onPressed: () async {
                  await _open(_onlineOrders());
                  await _checkOnline();
                },
                icon: _onlineIcon,
              ),
            IconButton(
              key: const Key('pos_orders'),
              tooltip: 'Đơn hàng',
              onPressed: () => _open(_orders()),
              icon: const Icon(Icons.receipt_long),
            ),
            if (_tabAllowed('kitchen'))
              IconButton(
                key: const Key('pos_kitchen'),
                tooltip: 'Màn hình bếp',
                onPressed: () => _open(_kitchen()),
                icon: const Icon(Icons.soup_kitchen),
              ),
            for (final a in _menuActions)
              IconButton(
                key: Key(a.key),
                tooltip: a.label,
                onPressed: a.run,
                icon: Icon(a.icon),
              ),
          ] else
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
            itemBuilder: (_, i) => ProductTile(
              products[i],
              // Món hết: chạm vào là hỏi bán lại, không thêm vào giỏ.
              (p) {
                if (!_can('sell')) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Bạn không được bán hàng.')),
                  );
                } else if (p.soldOut) {
                  _toggleSoldOut(p);
                } else if (p.remaining == 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '${p.name} đã hết suất hôm nay. '
                        'Tăng số suất ở Quản lý thực đơn.',
                      ),
                    ),
                  );
                } else {
                  _cart.add(p);
                }
              },
              onLongPress: _can('sell')
                  ? () => _toggleSoldOut(products[i])
                  : null,
            ),
          );
    final cart = _CartPanel(
      cart: _cart,
      toppings: menu.toppings,
      discountCodes: menu.discountCodes,
      qrImageUrl: menu.qrImageUrl,
      api: widget.auth.api,
      onSold: _load, // để số suất còn lại cập nhật
      loyalty: menu.loyaltyEnabled,
      canDebt: _can('debt_sell'),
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

class _CartPanel extends StatelessWidget {
  const _CartPanel({
    required this.cart,
    required this.toppings,
    required this.api,
    required this.discountCodes,
    required this.qrImageUrl,
    required this.onSold,
    required this.loyalty,
    required this.canDebt,
  });
  final bool loyalty; // quán có bật tích điểm
  final bool canDebt;
  final VoidCallback onSold;
  final String? qrImageUrl;
  final List<String> discountCodes;
  final PosCart cart;
  final List<PosTopping> toppings;
  final ApiClient api;

  /// Bán ghi nợ: hỏi ghi cho ai rồi tạo đơn. Lỗi thì báo, giỏ còn nguyên.
  Future<Map<String, dynamic>?> _sellOnDebt(
    BuildContext context,
    int total,
  ) async {
    final debtor = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => DebtorDialog(api: api, total: total),
    );
    if (debtor == null || !context.mounted) return null;
    final messenger = ScaffoldMessenger.of(context);
    try {
      return await api.post('/pos/orders', {
        'request_id': cart.requestId,
        ...cart.toJson(),
        'payment_method': 'debt',
        ...debtor,
      });
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return null;
    }
  }

  Future<void> _pay(
    BuildContext context, {
    bool transfer = false,
    bool debt = false,
  }) async {
    var total = cart.total;
    // Có mã giảm giá, chuyển khoản hay ghi nợ: hỏi server số tiền trước.
    if (transfer || debt || cart.discountCode != null || cart.redeem) {
      try {
        total = (await api.post('/pos/quote', cart.toJson()))['total'];
      } on ApiException catch (e) {
        if (!context.mounted) return;
        cart.discountCode = null;
        cart.redeem = false;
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
    final order = debt
        ? await _sellOnDebt(context, total)
        : await showDialog<Map<String, dynamic>>(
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
    onSold();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          '${debt ? 'Đã ghi nợ' : 'Đã thu tiền'} · ${order['order_code']}',
        ),
        content: Text(
          'Tổng ${formatPrice(order['total'])}\n'
          '${switch (order['payment_method']) {
            'vietqr' => 'Đã nhận chuyển khoản',
            'debt' => 'Ghi nợ cho ${order['customer_name']}',
            _ => 'Tiền thừa ${formatPrice(order['change'])}',
          }}',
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
                            builder: (_) => LineSheet(cart, line, toppings),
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
                if (loyalty)
                  LoyaltyButton(
                    api: api,
                    value: (phone: cart.phone, redeem: cart.redeem),
                    onChanged: (c) {
                      cart.phone = c.phone;
                      cart.redeem = c.redeem;
                      cart.changed();
                    },
                  ),
                if (cart.redeem)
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
                if (canDebt)
                  TextButton(
                    key: const Key('pos_pay_debt'),
                    onPressed: cart.lines.isEmpty || cart.redeem
                        ? null
                        : () => _pay(context, debt: true),
                    child: const Text('Ghi nợ'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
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
