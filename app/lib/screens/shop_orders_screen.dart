// Màn "Đơn của quán" — chỉ nhân viên, chủ quán (khung tab chỉ thêm tab này cho hai vai trò đó;
// server vẫn tự kiểm quyền: khách gọi việc 24 / 22 / 14 nhận 403).
// Theo docs/wireframe/don-cua-quan.html và docs/api.md việc 24, 22, 14.
// - Danh sách đơn chưa giao (việc 24), giờ lấy sớm nhất trước: mã đơn, các món, giờ lấy, ghi chú, trạng thái.
// - Mỗi đơn một nút sang trạng thái kế tiếp: Bắt đầu pha → Xong (việc 22) → Đã giao (việc 14).
//   Bấm xong cập nhật đúng dòng đó theo trạng thái server trả; đã giao thì dòng rời danh sách.
//   Đơn VietQR chưa trả: nút khóa "Chưa chuyển khoản" (server chặn PAYMENT_PENDING).
// - 4 trạng thái: đang tải · lỗi (Thử lại) · trống · có đơn. Tải khi mở tab, kéo xuống hoặc nút Tải lại để tải lại.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../history.dart';
import '../order.dart';
import '../shop_orders.dart';
import '../widgets.dart';

class ShopOrdersScreen extends StatefulWidget {
  const ShopOrdersScreen({super.key, required this.api, this.active = true});

  static const String title = 'Đơn của quán';

  final ApiClient api;

  /// Tab đang mở: chỉ tải khi mở tab; mỗi lần mở lại tab cũng tải lại.
  final bool active;

  @override
  State<ShopOrdersScreen> createState() => _ShopOrdersScreenState();
}

class _ShopOrdersScreenState extends State<ShopOrdersScreen> {
  List<ShopOrder>? _orders;
  bool _loading = false;
  ApiException? _error;

  /// Đơn đang chờ server sau khi bấm nút (khóa nút của đơn đó).
  final Set<String> _busy = {};

  /// Đếm lần tải: câu trả lời cũ về muộn thì bỏ.
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    if (widget.active) unawaited(_refresh());
  }

  @override
  void didUpdateWidget(ShopOrdersScreen old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) unawaited(_refresh());
  }

  /// Tải lại cả danh sách (giữ danh sách đang có trong lúc chờ).
  Future<void> _refresh() async {
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final orders = await fetchShopOrders(widget.api);
      if (!mounted || seq != _seq) return;
      setState(() {
        _orders = orders;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _advance(ShopOrder order, ShopAction action) async {
    final code = order.orderCode;
    if (_busy.contains(code)) return;
    setState(() => _busy.add(code));
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
    try {
      final next = await advanceShopOrder(widget.api, action, code);
      if (!mounted) return;
      setState(() {
        _orders = [
          for (final o in _orders ?? const <ShopOrder>[])
            if (o.orderCode != code)
              o
            // Đã nhận / đã hủy: không còn là đơn chưa giao.
            else if (next != OrderStatus.pickedUp &&
                next != OrderStatus.cancelled)
              o.withStatus(next),
        ];
      });
      if (next == OrderStatus.pickedUp) say('Đã giao $code');
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isNetwork) {
        say('Mất mạng, thử lại');
      } else {
        // Ví dụ người khác vừa đổi đơn này, hoặc khách vừa hủy: báo câu của server rồi tải lại cho đúng.
        say(e.message);
        unawaited(_refresh());
      }
    } finally {
      if (mounted) setState(() => _busy.remove(code));
    }
  }

  @override
  Widget build(BuildContext context) {
    final orders = _orders;
    final Widget body;
    if (orders == null) {
      final error = _error;
      body = error != null
          ? ErrorView(
              message: error.isNetwork
                  ? 'Mất mạng'
                  : error.status == 403
                  ? error.message
                  : 'Không tải được đơn của quán',
              onRetry: _refresh,
            )
          : _loading
          ? const Center(
              key: Key('shop_orders_loading'),
              child: CircularProgressIndicator(),
            )
          // Tab chưa mở thì chưa tải.
          : const SizedBox.shrink();
    } else if (orders.isEmpty) {
      body = RefreshIndicator(
        onRefresh: _refresh,
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: box.maxHeight,
              child: const EmptyView(
                key: Key('shop_orders_empty'),
                message: 'Chưa có đơn nào cần làm',
                icon: Icons.coffee_outlined,
              ),
            ),
          ),
        ),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _refresh,
        child: ListView.builder(
          key: const Key('shop_orders_list'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          itemCount: orders.length,
          itemBuilder: (context, i) => _ShopOrderCard(
            order: orders[i],
            busy: _busy.contains(orders[i].orderCode),
            onAdvance: (action) => _advance(orders[i], action),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text(ShopOrdersScreen.title),
        actions: [
          TextButton(
            key: const Key('shop_orders_reload'),
            onPressed: _loading ? null : _refresh,
            child: const Text('Tải lại'),
          ),
        ],
      ),
      body: Column(
        children: [
          // Tải lại thất bại nhưng còn danh sách cũ: báo một dòng, giữ danh sách.
          if (_error != null && orders != null)
            MaterialBanner(
              key: const Key('shop_orders_stale'),
              content: Text(
                _error!.isNetwork
                    ? 'Mất mạng, đang hiện danh sách lần trước'
                    : _error!.message,
              ),
              actions: [
                TextButton(onPressed: _refresh, child: const Text('Thử lại')),
              ],
            ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _ShopOrderCard extends StatelessWidget {
  const _ShopOrderCard({
    required this.order,
    required this.busy,
    required this.onAdvance,
  });

  final ShopOrder order;
  final bool busy;
  final void Function(ShopAction action) onAdvance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final code = order.orderCode;
    final action = order.nextAction;
    return Card(
      key: Key('shop_order_$code'),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(code, style: theme.textTheme.titleMedium)),
                const SizedBox(width: 8),
                Container(
                  key: Key('shop_status_$code'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    order.status.label,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Lấy lúc ${vnDateTime(order.pickupAt)}',
              key: Key('shop_pickup_$code'),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            for (final line in order.items)
              Text(line.label, style: theme.textTheme.bodyLarge),
            if (order.note != null) ...[
              const SizedBox(height: 4),
              Text(
                'Ghi chú: ${order.note}',
                key: Key('shop_note_$code'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
            if (action != null) ...[
              const Divider(height: 20),
              if (order.waitingPayment) ...[
                FilledButton(
                  key: Key('shop_action_$code'),
                  onPressed: null,
                  child: const Text('Chưa chuyển khoản'),
                ),
                const SizedBox(height: 4),
                Text(
                  'Đơn VietQR chưa trả: chưa pha hay giao được',
                  key: Key('shop_unpaid_$code'),
                  style: theme.textTheme.bodySmall,
                ),
              ] else
                PrimaryButton(
                  key: Key('shop_action_$code'),
                  label: action.label,
                  loading: busy,
                  onPressed: () => onAdvance(action),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
