// Màn 7 — Theo dõi đơn (UC07, UC06, UC14). Theo docs/dac-ta/man-hinh.md mục 7, hình phác docs/wireframe/theo-doi-don.html,
// docs/api.md việc 11 (GET /orders/{order_code}) và việc 12 (POST /orders/{order_code}/cancel).
// - Mã đơn, trạng thái (Đã đặt → Đang pha → Xong → Đã nhận, hoặc Đã hủy), giờ lấy, món, tiền (server), cách trả, đã trả chưa.
// - Đơn VietQR chưa trả: nội dung chuyển khoản và thời gian còn lại tới hạn trả (server trả `payment_deadline`).
// - Đơn đã hủy: nói rõ vì khách hủy hay vì quá 15 phút chưa chuyển khoản (`cancel_reason`).
// - Tự cập nhật qua kênh WebSocket (docs/api.md mục "Báo tin trực tiếp", lib/order_live.dart): quán đổi trạng thái
//   thì tải lại đơn (việc 11) để có đủ thông tin mới; một dòng nhỏ báo kênh đang nối hay đang nối lại.
//   Vẫn còn "Tải lại" bằng tay (nút trên thanh tiêu đề, hoặc kéo xuống). Không có kênh (bản web, test) thì chỉ Tải lại.
// - Mất mạng lúc tải lại: giữ trạng thái lần tải trước, ghi rõ giờ tải [ĐOÁN, chờ chủ quán]; lần đầu thì hiện lỗi + Thử lại.
// - "Hủy đơn": chỉ hiện khi quán chưa pha; hỏi lại cho chắc; khóa nút trong lúc chờ; bấm lại sau mất mạng vẫn an toàn.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';
import '../order.dart';
import '../order_live.dart';
import '../widgets.dart';

class OrderTrackingScreen extends StatefulWidget {
  const OrderTrackingScreen({
    super.key,
    required this.api,
    required this.orderCode,
    this.now = DateTime.now,
  });

  static const String title = 'Theo dõi đơn';

  final ApiClient api;
  final String orderCode;

  /// Đồng hồ, để test đặt giờ cố định.
  final DateTime Function() now;

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen> {
  OrderDetail? _order;
  bool _loading = true;

  /// Lỗi lần tải đầu (chưa có gì để hiện).
  ApiException? _loadError;

  /// Tải lại hỏng nhưng còn dữ liệu cũ: hiện dòng báo kèm giờ của lần tải được.
  bool _stale = false;
  DateTime? _loadedAt;

  bool _cancelling = false;
  String? _cancelError;

  /// Đếm ngược hạn chuyển khoản, chỉ chạy khi đơn VietQR còn chờ trả.
  Timer? _ticker;

  /// Kênh báo tin trực tiếp; null khi không có bộ nối (bản web, test).
  OrderLiveChannel? _live;
  LiveState? _liveState;

  /// Trạng thái kênh báo gần nhất; khác trạng thái đang hiện thì tải lại đơn.
  OrderStatus? _liveStatus;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    final connector = widget.api.liveConnector;
    if (connector != null) {
      _liveState = LiveState.connecting;
      _live = OrderLiveChannel(
        api: widget.api,
        connector: connector,
        orderCode: widget.orderCode,
        onStatus: _onLiveStatus,
        onState: (state) {
          if (mounted && _live != null) setState(() => _liveState = state);
        },
      )..start();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    // Bỏ tham chiếu trước để kênh báo "đã dừng" lúc đóng không gọi setState trên màn đang bị bỏ.
    final live = _live;
    _live = null;
    unawaited(live?.dispose());
    super.dispose();
  }

  void _onLiveStatus(OrderStatus status) {
    _liveStatus = status;
    if (!mounted || _live == null) return;
    final order = _order;
    if (order == null || order.status == status) return;
    // Đổi trạng thái ngay theo tin, rồi tải lại cả đơn (lý do hủy, giờ nhận…) ở phía sau.
    // Đang tải thì để _load xem lại khi xong.
    setState(() => _order = order.withStatus(status));
    if (!_loading) unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final order = await fetchOrder(widget.api, widget.orderCode);
      if (!mounted) return;
      _show(order);
      // Kênh báo trạng thái khác trong lúc đang tải (tin về giữa chừng): tải lại một lần nữa.
      final live = _liveStatus;
      if (live != null &&
          live != order.status &&
          _isAfter(live, order.status)) {
        unawaited(_load());
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_order == null) {
          _loadError = e;
        } else {
          _stale = true;
        }
      });
    }
  }

  /// Trạng thái [a] đứng sau [b] trên đường đi của đơn (để không tải lại mãi khi tin cũ về muộn).
  static bool _isAfter(OrderStatus a, OrderStatus b) {
    if (b == OrderStatus.pickedUp || b == OrderStatus.cancelled) return false;
    if (a == OrderStatus.cancelled) return true;
    return OrderStatus.steps.indexOf(a) > OrderStatus.steps.indexOf(b);
  }

  void _show(OrderDetail order) {
    setState(() {
      _order = order;
      _loading = false;
      _loadError = null;
      _stale = false;
      _loadedAt = widget.now();
    });
    _ticker?.cancel();
    _ticker = order.awaitingTransfer && order.paymentDeadline != null
        ? Timer.periodic(const Duration(seconds: 1), (_) {
            if (mounted) setState(() {});
          })
        : null;
  }

  Future<void> _confirmCancel() async {
    final order = _order!;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Hủy đơn ${order.orderCode}?'),
        content: Text(
          order.paymentStatus == 'paid'
              ? 'Quán sẽ không pha đơn này. Đơn đã chuyển khoản: cách hoàn tiền quán sẽ báo sau.'
              : 'Quán sẽ không pha đơn này.',
        ),
        actions: [
          TextButton(
            key: const Key('cancel_dialog_no'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Không'),
          ),
          TextButton(
            key: const Key('cancel_dialog_yes'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Hủy đơn'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted || _cancelling) return;

    setState(() {
      _cancelling = true;
      _cancelError = null;
    });
    try {
      final cancelled = await cancelOrder(widget.api, order.orderCode);
      if (!mounted) return;
      _show(cancelled);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(
        () =>
            _cancelError = e.isNetwork ? 'Mất mạng, bấm lại để thử' : e.message,
      );
      // Quán vừa bắt đầu pha / đơn vừa đổi: tải lại để thấy trạng thái mới.
      if (e.status == 409) unawaited(_load());
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    final Widget body;
    if (order == null) {
      final error = _loadError;
      if (_loading || error == null) {
        body = const Center(
          key: Key('order_loading'),
          child: CircularProgressIndicator(),
        );
      } else if (error.status == 404) {
        body = EmptyView(
          key: const Key('order_not_found'),
          message: error.message, // "Không tìm thấy đơn này." (server)
          icon: Icons.search_off,
        );
      } else {
        body = ErrorView(
          message: error.isNetwork ? 'Mất mạng' : 'Không tải được đơn',
          onRetry: _load,
        );
      }
    } else {
      body = RefreshIndicator(onRefresh: _load, child: _detail(context, order));
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text(OrderTrackingScreen.title),
        actions: [
          IconButton(
            key: const Key('order_refresh'),
            tooltip: 'Tải lại',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: body,
      bottomNavigationBar: order != null && order.canCancel
          ? _cancelBar(context)
          : null,
    );
  }

  /// Dòng nhỏ dưới trạng thái nói kênh đang thế nào; null thì không hiện (không có kênh, đơn đã xong).
  ({bool ok, String text})? _liveLine(OrderDetail order) {
    if (order.status == OrderStatus.pickedUp ||
        order.status == OrderStatus.cancelled) {
      return null;
    }
    return switch (_liveState) {
      LiveState.live => (ok: true, text: 'Tự cập nhật khi quán đổi trạng thái'),
      LiveState.connecting => (ok: false, text: 'Đang nối để tự cập nhật…'),
      LiveState.offline => (ok: false, text: 'Mất kết nối, đang nối lại…'),
      LiveState.stopped || null => null,
    };
  }

  Widget _detail(BuildContext context, OrderDetail order) {
    final theme = Theme.of(context);
    final now = widget.now();
    return ListView(
      key: const Key('order_body'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        if (_stale)
          Container(
            key: const Key('order_stale'),
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
            decoration: BoxDecoration(
              color: theme.colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Mất mạng — đang hiện trạng thái lúc ${vnClock(_loadedAt!)}',
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
                TextButton(onPressed: _load, child: const Text('Thử lại')),
              ],
            ),
          ),
        Text('Mã đơn', style: theme.textTheme.titleMedium),
        SelectableText(
          order.orderCode,
          key: const Key('order_code'),
          style: theme.textTheme.headlineMedium,
        ),
        const SizedBox(height: 16),
        Text('Trạng thái', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        _StatusSteps(status: order.status),
        if (_liveLine(order) case final line?) ...[
          const SizedBox(height: 6),
          Row(
            key: const Key('order_live'),
            children: [
              Icon(
                line.ok ? Icons.bolt : Icons.sync_problem,
                size: 16,
                color: line.ok
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outline,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(line.text, style: theme.textTheme.bodySmall),
              ),
            ],
          ),
        ],
        // Lỗi khi hủy: để ở đây (không ở thanh nút) vì quán vừa pha thì nút Hủy biến mất sau khi tải lại.
        if (_cancelError != null) ...[
          const SizedBox(height: 8),
          Text(
            _cancelError!,
            key: const Key('cancel_error'),
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
        if (order.cancelMessage != null) ...[
          const SizedBox(height: 8),
          Text(
            order.cancelMessage!,
            key: const Key('order_cancel_message'),
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: 16),
        _row(
          context,
          'Giờ lấy',
          vnPickupLabel(order.pickupAt, now),
          key: 'order_pickup',
          bold: true,
        ),
        const Divider(height: 24),
        for (final line in order.items)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    '${[line.productName, if (line.optionsLabel.isNotEmpty) line.optionsLabel].join(' · ')} × ${line.quantity}',
                  ),
                ),
                const SizedBox(width: 8),
                Text(formatPrice(line.lineTotal)),
              ],
            ),
          ),
        const Divider(height: 24),
        _row(
          context,
          'Tạm tính',
          formatPrice(order.subtotal),
          key: 'order_subtotal',
        ),
        if (order.voucherDiscount > 0)
          _row(
            context,
            order.voucherCode == null
                ? 'Giảm giá'
                : 'Giảm giá (${order.voucherCode})',
            '−${formatPrice(order.voucherDiscount)}',
            key: 'order_discount',
          ),
        if (order.pointsUsed > 0)
          _row(
            context,
            'Điểm đã dùng (${order.pointsUsed} điểm)',
            '−${formatPrice(order.pointsDiscount)}',
            key: 'order_points',
          ),
        _row(
          context,
          'Tổng tiền',
          formatPrice(order.total),
          key: 'order_total',
          bold: true,
        ),
        const Divider(height: 24),
        _row(context, 'Cách trả', order.paymentLabel),
        _row(
          context,
          'Đã trả chưa',
          order.paidLabel,
          key: 'order_paid',
          bold: true,
        ),
        if (order.awaitingTransfer && order.paymentDeadline != null)
          _transferBox(context, order, now),
        if (order.note != null && order.note!.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Ghi chú: ${order.note}', key: const Key('order_note')),
        ],
      ],
    );
  }

  Widget _transferBox(BuildContext context, OrderDetail order, DateTime now) {
    final theme = Theme.of(context);
    final left = order.paymentDeadline!.difference(now);
    final expired = left <= Duration.zero;
    return Container(
      key: const Key('order_transfer'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outline),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Chuyển khoản ${formatPrice(order.total)} với nội dung ${order.orderCode}. '
            'Quá hạn đơn sẽ tự hủy.',
          ),
          const SizedBox(height: 8),
          expired
              ? Text(
                  'Đã quá hạn chuyển khoản, bấm Tải lại để xem trạng thái mới',
                  key: const Key('order_countdown'),
                  style: TextStyle(color: theme.colorScheme.error),
                )
              : _row(
                  context,
                  'Thời gian còn lại',
                  countdownLabel(left),
                  key: 'order_countdown',
                  bold: true,
                ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    String? key,
    bool bold = false,
  }) {
    final style = bold ? Theme.of(context).textTheme.titleMedium : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      // Giá trị cũng được xuống dòng: chữ phóng to + "Chuyển khoản VietQR" không làm tràn màn 360 px.
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              key: key == null ? null : Key(key),
              style: style,
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }

  Widget _cancelBar(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              key: const Key('cancel_order_button'),
              onPressed: _cancelling ? null : _confirmCancel,
              child: _cancelling
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Hủy đơn'),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Đã đặt → Đang pha → Xong → Đã nhận; bước đã qua có dấu ✓, bước hiện tại tô đậm.
/// Đơn đã hủy chỉ hiện một ô "Đã hủy".
class _StatusSteps extends StatelessWidget {
  const _StatusSteps({required this.status});

  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final steps = status == OrderStatus.cancelled
        ? const [OrderStatus.cancelled]
        : OrderStatus.steps;
    final current = steps.indexOf(status);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < steps.length; i++)
          Chip(
            key: Key('status_${steps[i].code}'),
            avatar: i < current ? const Icon(Icons.check, size: 18) : null,
            label: Text(
              steps[i].label,
              style: i == current
                  ? TextStyle(
                      fontWeight: FontWeight.w700,
                      color: status == OrderStatus.cancelled
                          ? scheme.onErrorContainer
                          : scheme.onPrimaryContainer,
                    )
                  : null,
            ),
            backgroundColor: i == current
                ? (status == OrderStatus.cancelled
                      ? scheme.errorContainer
                      : scheme.primaryContainer)
                : null,
            side: i == current
                ? BorderSide(
                    color: status == OrderStatus.cancelled
                        ? scheme.error
                        : scheme.primary,
                  )
                : null,
          ),
      ],
    );
  }
}
