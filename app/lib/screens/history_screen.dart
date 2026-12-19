// Màn 8 — Lịch sử (UC08, UC07). Theo docs/dac-ta/man-hinh.md mục 8, docs/api.md việc 10 (chia trang), 11, 7.
// - Danh sách đơn của mình, mới nhất trước: ngày giờ đặt, mã đơn, số món, tổng tiền (server), trạng thái.
// - Tải khi mở tab (mỗi lần mở lại tab cũng tải lại, để thấy đơn vừa đặt / trạng thái mới); kéo xuống để tải lại.
// - Chia trang: cuộn gần cuối thì tải trang sau (20 đơn / trang).
// - Chạm một đơn → Theo dõi đơn; quay về thì tải lại.
// - "Đặt lại" (UC08): món còn bán vào giỏ (giữ size, đá, đường, số lượng) rồi mở Giỏ hàng; món không còn bán thì báo tên.
// - Chưa có đơn: "Chưa có đơn nào" + nút Xem thực đơn. Mất mạng: báo + Thử lại.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../cart.dart';
import '../history.dart';
import '../models.dart';
import '../order.dart';
import '../widgets.dart';
import 'cart_screen.dart';
import 'order_tracking_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.api,
    required this.cart,
    this.active = true,
    this.onBrowseMenu,
  });

  static const String title = 'Lịch sử';

  final ApiClient api;
  final CartController cart;

  /// Tab đang mở: chỉ tải khi khách mở tab (khung 4 tab dựng sẵn mọi tab).
  final bool active;

  /// Nút "Xem thực đơn" khi chưa có đơn: chuyển sang tab Trang chủ.
  final VoidCallback? onBrowseMenu;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _scroll = ScrollController();

  List<OrderSummary>? _orders;
  int _page = 0;
  bool _hasNext = false;
  bool _loading = false;
  ApiException? _error;

  bool _loadingMore = false;
  bool _moreFailed = false;

  /// Đơn đang "Đặt lại" (khóa nút của đơn đó).
  String? _reordering;

  /// Đếm lần tải trang 1: câu trả lời cũ về muộn thì bỏ.
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
    if (widget.active) unawaited(_refresh());
  }

  @override
  void didUpdateWidget(HistoryScreen old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) unawaited(_refresh());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Tải lại từ trang 1 (giữ danh sách đang có trong lúc chờ).
  Future<void> _refresh() async {
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await fetchOrderHistory(widget.api);
      if (!mounted || seq != _seq) return;
      setState(() {
        _orders = page.orders;
        _page = page.page;
        _hasNext = page.hasNext;
        _moreFailed = false;
        _loading = false;
      });
      _afterLayout();
    } on ApiException catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  // Trang đầu chưa đủ dài để cuộn mà còn trang sau: tải tiếp luôn.
  void _afterLayout() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoadMore());

  void _maybeLoadMore() {
    if (!_hasNext || _loadingMore || _moreFailed || _loading) return;
    if (!_scroll.hasClients || _scroll.position.extentAfter > 300) return;
    unawaited(_loadMore());
  }

  Future<void> _loadMore() async {
    final seq = _seq;
    setState(() {
      _loadingMore = true;
      _moreFailed = false;
    });
    try {
      final page = await fetchOrderHistory(widget.api, page: _page + 1);
      if (!mounted || seq != _seq) return;
      setState(() {
        // Có đơn mới chen vào giữa hai lần tải thì một đơn có thể lặp lại: bỏ đơn đã có.
        final seen = {for (final o in _orders!) o.orderCode};
        _orders = [
          ..._orders!,
          for (final o in page.orders)
            if (!seen.contains(o.orderCode)) o,
        ];
        _page = page.page;
        _hasNext = page.hasNext;
      });
      _afterLayout();
    } on ApiException {
      if (mounted && seq == _seq) setState(() => _moreFailed = true);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _open(OrderSummary order) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            OrderTrackingScreen(api: widget.api, orderCode: order.orderCode),
      ),
    );
    if (mounted) unawaited(_refresh()); // có thể vừa hủy đơn
  }

  Future<void> _reorder(OrderSummary order) async {
    if (_reordering != null) return;
    setState(() => _reordering = order.orderCode);
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
    try {
      final plan = await reorder(widget.api, order.orderCode, widget.cart);
      if (!mounted) return;
      final gone = plan.unavailable.join(', ');
      if (plan.lines.isEmpty) {
        say('Các món của đơn này không còn bán: $gone');
        return;
      }
      if (gone.isNotEmpty) {
        say('Không còn bán: $gone. Các món khác đã vào giỏ.');
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CartScreen(api: widget.api, cart: widget.cart),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) say(e.isNetwork ? 'Mất mạng, thử lại' : e.message);
    } finally {
      if (mounted) setState(() => _reordering = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final orders = _orders;
    final Widget body;
    if (orders == null) {
      final error = _error;
      body = error == null
          // Tab chưa mở thì chưa tải, không để vòng quay chạy ngầm.
          ? (_loading
                ? const Center(
                    key: Key('history_loading'),
                    child: CircularProgressIndicator(),
                  )
                : const SizedBox.shrink())
          : ErrorView(
              message: error.isNetwork ? 'Mất mạng' : 'Không tải được lịch sử',
              onRetry: _refresh,
            );
    } else if (orders.isEmpty) {
      body = RefreshIndicator(
        onRefresh: _refresh,
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: box.maxHeight,
              child: EmptyView(
                key: const Key('history_empty'),
                message: 'Chưa có đơn nào',
                icon: Icons.receipt_long_outlined,
                actionLabel: widget.onBrowseMenu == null
                    ? null
                    : 'Xem thực đơn',
                onAction: widget.onBrowseMenu,
              ),
            ),
          ),
        ),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _refresh,
        child: ListView.builder(
          key: const Key('history_list'),
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          itemCount: orders.length + 1,
          itemBuilder: (context, i) => i < orders.length
              ? _OrderCard(
                  order: orders[i],
                  reordering: _reordering == orders[i].orderCode,
                  onOpen: () => _open(orders[i]),
                  onReorder: _reordering == null
                      ? () => _reorder(orders[i])
                      : null,
                )
              : _footer(context),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text(HistoryScreen.title)),
      body: Column(
        children: [
          // Tải lại thất bại nhưng còn danh sách cũ: báo một dòng, giữ danh sách.
          if (_error != null && orders != null)
            MaterialBanner(
              key: const Key('history_stale'),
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

  Widget _footer(BuildContext context) {
    if (_loadingMore) {
      return const Padding(
        key: Key('history_more_loading'),
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_moreFailed) {
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            const Text('Không tải được các đơn cũ hơn'),
            TextButton(
              key: const Key('history_more_retry'),
              onPressed: _loadMore,
              child: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }
    return const SizedBox(height: 8);
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({
    required this.order,
    required this.reordering,
    required this.onOpen,
    required this.onReorder,
  });

  final OrderSummary order;
  final bool reordering;
  final VoidCallback onOpen;
  final VoidCallback? onReorder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cancelled = order.status == OrderStatus.cancelled;
    final code = order.orderCode;
    return Card(
      key: Key('history_$code'),
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(code, style: theme.textTheme.titleMedium),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    key: Key('history_status_$code'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: cancelled
                          ? scheme.errorContainer
                          : scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      order.status.label,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: cancelled
                            ? scheme.onErrorContainer
                            : scheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${vnDateTime(order.createdAt)} · ${order.itemCount} món',
                key: Key('history_meta_$code'),
                style: theme.textTheme.bodyMedium,
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      formatPrice(order.total),
                      key: Key('history_total_$code'),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  TextButton.icon(
                    key: Key('reorder_$code'),
                    onPressed: onReorder,
                    icon: reordering
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.replay),
                    label: const Text('Đặt lại'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
