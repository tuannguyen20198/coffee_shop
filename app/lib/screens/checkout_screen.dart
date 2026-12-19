// Màn 6 — Thanh toán (UC05). Theo docs/dac-ta/man-hinh.md mục 6, hình phác docs/wireframe/thanh-toan.html,
// docs/api.md việc 8 (tạm tính), 9 (đặt đơn), 21 (giờ mở cửa).
// - Tóm tắt món; giờ lấy hôm nay trong giờ mở cửa (6:30 – 21:00 khi server chưa có việc 21);
//   cách trả tiền mặt / VietQR; ghi chú tối đa 200 ký tự. Nhập sai thì báo ngay dưới ô.
// - Tạm tính, giảm giá, tổng tiền lấy từ server (việc 8). App không gửi giá hay tổng tiền.
// - "Xác nhận": khóa nút trong lúc chờ; bấm lại (kể cả sau khi mất mạng) gửi cùng `request_id` → chỉ một đơn.
// - Lỗi: giữ nguyên chữ đã nhập và giỏ. Thành công: xóa giỏ, hiện mã đơn; "Xem đơn" → Theo dõi đơn.
// - Chưa có: dùng điểm (việc 13 chưa có ở server), mã VietQR dạng hình (cần thêm gói).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../cart.dart';
import '../models.dart';
import '../order.dart';
import '../widgets.dart';
import 'order_tracking_screen.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({
    super.key,
    required this.api,
    required this.cart,
    this.voucherCode,
    this.now = DateTime.now,
  });

  static const String title = 'Thanh toán';

  final ApiClient api;
  final CartController cart;

  /// Mã giảm giá khách đã áp dụng ở Giỏ hàng.
  final String? voucherCode;

  /// Đồng hồ, để test đặt giờ cố định.
  final DateTime Function() now;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _pickupField = TextEditingController();
  final _noteField = TextEditingController();
  final _ids = RequestIdKeeper();

  ShopHours _hours = ShopHours.fallback;
  PaymentMethod _payment = PaymentMethod.cash;
  String? _voucher;

  String? _pickupError;
  String? _noteError;
  String? _voucherError;

  /// Lỗi chung (món hết, mất mạng...) hiện trên nút Xác nhận.
  String? _error;

  CartQuote? _quote;
  bool _submitting = false;
  PlacedOrder? _placed;

  @override
  void initState() {
    super.initState();
    _voucher = widget.voucherCode;
    _pickupField.text = suggestedPickup(widget.now(), _hours) ?? '';
    unawaited(_loadHours());
    unawaited(_requote());
  }

  @override
  void dispose() {
    _pickupField.dispose();
    _noteField.dispose();
    super.dispose();
  }

  Future<void> _loadHours() async {
    final hours = await fetchShopHours(widget.api);
    if (!mounted) return;
    setState(() {
      _hours = hours;
      if (_pickupError != null) {
        _pickupError = pickupError(_pickupField.text, widget.now(), hours);
      }
    });
  }

  /// Việc 8: số tiền để khách xem trước khi đặt. Mã không còn dùng được → bỏ mã, báo dưới dòng mã.
  Future<void> _requote() async {
    final items = widget.cart.items;
    if (items.isEmpty) return;
    try {
      final quote = await fetchQuote(widget.api, items, voucherCode: _voucher);
      if (mounted) setState(() => _quote = quote);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'VOUCHER_INVALID' && _voucher != null) {
        setState(() {
          _voucherError = e.message;
          _voucher = null;
        });
        await _requote();
      } else {
        setState(() => _quote = null);
      }
    }
  }

  void _removeVoucher() {
    setState(() {
      _voucher = null;
      _voucherError = null;
      _quote = null;
    });
    unawaited(_requote());
  }

  Future<void> _pickTime() async {
    final current = parseHhmm(_pickupField.text);
    final picked = await showTimePicker(
      context: context,
      initialTime: current == null
          ? TimeOfDay(hour: _hours.openMinutes ~/ 60, minute: 0)
          : TimeOfDay(hour: current ~/ 60, minute: current % 60),
      helpText: 'Giờ lấy (${_hours.label})',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    _pickupField.text = hhmm(picked.hour * 60 + picked.minute);
    _onPickupChanged(_pickupField.text);
  }

  void _onPickupChanged(String text) => setState(() {
    _pickupError = pickupError(text, widget.now(), _hours);
  });

  Future<void> _submit() async {
    if (_submitting) return; // bấm liên tục: lần sau bị bỏ qua
    final now = widget.now();
    final pErr = pickupError(_pickupField.text, now, _hours);
    final nErr = noteError(_noteField.text);
    setState(() {
      _pickupError = pErr;
      _noteError = nErr;
      _error = null;
    });
    if (pErr != null || nErr != null) return;

    final body = orderBody(
      items: widget.cart.items,
      pickupAt: pickupIso(_pickupField.text, now),
      payment: _payment,
      voucherCode: _voucher,
      note: _noteField.text,
    );
    final requestId = _ids.idFor(body);
    setState(() => _submitting = true);
    try {
      final order = await placeOrder(widget.api, body, requestId);
      if (!mounted) return;
      widget.cart.clear();
      setState(() => _placed = order);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _showError(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // Lỗi đúng ô thì hiện dưới ô đó; còn lại hiện trên nút Xác nhận. Không xóa chữ, không đụng giỏ.
  void _showError(ApiException e) {
    final fields = e.fieldErrors;
    switch (e.code) {
      case 'PICKUP_TIME_INVALID':
        _pickupError = e.message;
      case 'VOUCHER_INVALID':
        _voucherError = e.message;
      case 'PRODUCT_UNAVAILABLE':
        final ids = (e.details['product_ids'] as List?) ?? const [];
        final names = {
          for (final i in widget.cart.items)
            if (ids.contains(i.productId)) i.productName,
        };
        _error = names.isEmpty
            ? e.message
            : '${e.message} (${names.join(', ')})';
      case 'REQUEST_ID_REUSED':
        _ids.reset();
        _error = e.message;
      case 'VALIDATION_FAILED' when fields.isNotEmpty:
        _pickupError = fields['pickup_at'] ?? _pickupError;
        _noteError = fields['note'] ?? _noteError;
        _voucherError = fields['voucher_code'] ?? _voucherError;
        if (!fields.keys.any(
          (k) => const {'pickup_at', 'note', 'voucher_code'}.contains(k),
        )) {
          _error = e.message;
        }
      default:
        _error = e.isNetwork ? 'Mất mạng, bấm lại để thử' : e.message;
    }
  }

  void _backHome() => Navigator.of(context).popUntil((route) => route.isFirst);

  // Về Trang chủ rồi mở Theo dõi đơn: bấm quay lại ở Theo dõi đơn thì về Trang chủ, không về giỏ đã xóa.
  void _viewOrder(String orderCode) {
    final navigator = Navigator.of(context)..popUntil((route) => route.isFirst);
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              OrderTrackingScreen(api: widget.api, orderCode: orderCode),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final placed = _placed;
    if (placed != null) {
      // Đơn đã tạo: nút quay lại cũng về thẳng Trang chủ (giỏ đã xóa).
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _backHome();
        },
        child: Scaffold(
          appBar: AppBar(title: const Text('Đặt đơn thành công')),
          body: _success(context, placed),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PrimaryButton(
                    key: const Key('view_order_button'),
                    label: 'Xem đơn',
                    onPressed: () => _viewOrder(placed.orderCode),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    key: const Key('back_home_button'),
                    onPressed: _backHome,
                    child: const Text('Về Trang chủ'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text(CheckoutScreen.title)),
      body: ListView(
        key: const Key('checkout_body'),
        padding: const EdgeInsets.all(16),
        children: [
          _section(context, 'Món'),
          for (final i in widget.cart.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${[i.productName, if (i.optionsLabel.isNotEmpty) i.optionsLabel].join(' · ')} × ${i.quantity}',
              ),
            ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('pickup_field'),
            controller: _pickupField,
            enabled: !_submitting,
            keyboardType: TextInputType.datetime,
            onChanged: _onPickupChanged,
            decoration: InputDecoration(
              labelText: 'Giờ lấy hôm nay',
              hintText: '07:30',
              helperText: 'Quán mở ${_hours.label}',
              errorText: _pickupError,
              errorMaxLines: 2,
              suffixIcon: IconButton(
                key: const Key('pickup_picker'),
                tooltip: 'Chọn giờ',
                onPressed: _submitting ? null : _pickTime,
                icon: const Icon(Icons.schedule),
              ),
            ),
          ),
          if (_voucher != null || _voucherError != null) ...[
            const SizedBox(height: 16),
            _voucherRow(context),
          ],
          const SizedBox(height: 16),
          _section(context, 'Cách trả'),
          RadioGroup<PaymentMethod>(
            groupValue: _payment,
            onChanged: (v) {
              if (_submitting || v == null) return;
              setState(() => _payment = v);
            },
            child: Column(
              children: [
                for (final m in PaymentMethod.values)
                  RadioListTile<PaymentMethod>(
                    key: Key('payment_${m.code}'),
                    value: m,
                    enabled: !_submitting,
                    contentPadding: EdgeInsets.zero,
                    title: Text(m.label),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('note_field'),
            controller: _noteField,
            enabled: !_submitting,
            minLines: 2,
            maxLines: 4,
            onChanged: (text) => setState(() => _noteError = noteError(text)),
            decoration: InputDecoration(
              labelText: 'Ghi chú cho quán (không bắt buộc)',
              hintText: 'Ví dụ: ít ngọt giúp em',
              errorText: _noteError,
              counterText: '${_noteField.text.trim().length}/$maxNoteLength',
            ),
          ),
          const SizedBox(height: 16),
          _totals(context),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    _error!,
                    key: const Key('checkout_error'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              PrimaryButton(
                key: const Key('confirm_button'),
                label: 'Xác nhận',
                loading: _submitting,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _voucherRow(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _voucher == null
                    ? 'Không dùng mã giảm giá'
                    : 'Mã giảm giá: $_voucher',
                key: const Key('checkout_voucher'),
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (_voucher != null)
              TextButton(
                key: const Key('checkout_voucher_remove'),
                onPressed: _submitting ? null : _removeVoucher,
                child: const Text('Bỏ'),
              ),
          ],
        ),
        if (_voucherError != null)
          Text(
            _voucherError!,
            key: const Key('checkout_voucher_error'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
      ],
    );
  }

  Widget _totals(BuildContext context) {
    final theme = Theme.of(context);
    final quote = _quote;
    if (quote == null) {
      return Text(
        'Tổng tiền tính khi đặt',
        key: const Key('checkout_total_pending'),
        style: theme.textTheme.bodyMedium,
      );
    }
    Widget row(String label, String value, String key, {TextStyle? style}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Expanded(child: Text(label, style: style)),
              Text(value, key: Key('checkout_$key'), style: style),
            ],
          ),
        );
    return Column(
      children: [
        row('Tạm tính', formatPrice(quote.subtotal), 'subtotal'),
        if (quote.voucherDiscount > 0)
          row('Giảm giá', '−${formatPrice(quote.voucherDiscount)}', 'discount'),
        row(
          'Tổng tiền',
          formatPrice(quote.total),
          'total',
          style: theme.textTheme.titleLarge,
        ),
      ],
    );
  }

  Widget _success(BuildContext context, PlacedOrder order) {
    final theme = Theme.of(context);
    final pickup = DateTime.tryParse(order.pickupAt);
    final deadline = order.paymentDeadline == null
        ? null
        : DateTime.tryParse(order.paymentDeadline!);
    String vnTime(DateTime t) {
      final vn = vnNow(t);
      return hhmm(vn.hour * 60 + vn.minute);
    }

    return ListView(
      key: const Key('order_placed'),
      padding: const EdgeInsets.all(24),
      children: [
        Icon(Icons.check_circle, size: 64, color: theme.colorScheme.primary),
        const SizedBox(height: 12),
        Text(
          'Mã đơn',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        SelectableText(
          order.orderCode,
          key: const Key('order_code'),
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineMedium,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text('Tổng tiền', style: theme.textTheme.titleMedium),
            ),
            Text(
              formatPrice(order.total),
              key: const Key('order_total'),
              style: theme.textTheme.titleLarge,
            ),
          ],
        ),
        if (pickup != null) ...[
          const SizedBox(height: 8),
          Text('Giờ lấy: ${vnTime(pickup)}', key: const Key('order_pickup')),
        ],
        if (order.paymentMethod == PaymentMethod.vietqr.code) ...[
          const SizedBox(height: 16),
          Text(
            'Chuyển khoản ${formatPrice(order.total)} với nội dung '
            '${order.transferContent ?? order.orderCode}'
            '${deadline == null ? '' : ' trước ${vnTime(deadline)}'}. '
            'Quá hạn đơn sẽ tự hủy.',
            key: const Key('order_vietqr'),
          ),
        ] else ...[
          const SizedBox(height: 16),
          const Text('Trả tiền mặt khi tới quầy lấy món.'),
        ],
      ],
    );
  }
}
