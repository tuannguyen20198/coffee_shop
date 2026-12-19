// Màn 5 — Giỏ hàng (UC04, UC05). Theo docs/dac-ta/man-hinh.md mục 5, hình phác docs/wireframe/gio-hang.html.
// - Mỗi dòng: tên món, size · đá · đường, số lượng 1–20, nút Xóa.
// - Giá từng dòng, tiền giảm, tổng tiền: CHỈ lấy từ việc 8 (POST /orders/quote); app không tự cộng.
//   Server chưa tính được (mất mạng...) thì ghi "Tổng tiền tính khi đặt", các dòng không hiện giá.
// - Ô mã giảm giá: hỏi server ở việc 8; mã sai / hết hạn thì hiện câu tiếng Việt của server dưới ô.
// - Giỏ trống: nút "Xem thực đơn" về Trang chủ.
// - Nút "Thanh toán" mở màn Thanh toán (mang theo mã giảm giá đang áp dụng).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../cart.dart';
import '../models.dart';
import '../widgets.dart';
import 'checkout_screen.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key, required this.api, required this.cart});

  static const String title = 'Giỏ hàng';

  final ApiClient api;
  final CartController cart;

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final _voucherField = TextEditingController();

  CartQuote? _quote;
  bool _quoting = false;

  /// Mã server đã nhận (đang được giảm).
  String? _appliedCode;

  /// Câu lỗi dưới ô mã (lấy từ server, hoặc "Mất mạng, thử lại").
  String? _voucherError;
  bool _applying = false;

  /// Món server báo đã hết (PRODUCT_UNAVAILABLE).
  Set<int> _unavailable = {};

  /// Đếm lần hỏi server: câu trả lời cũ về muộn thì bỏ qua.
  int _seq = 0;

  CartController get _cart => widget.cart;

  @override
  void initState() {
    super.initState();
    _cart.addListener(_onCartChanged);
    unawaited(_requote());
  }

  @override
  void dispose() {
    _cart.removeListener(_onCartChanged);
    _voucherField.dispose();
    super.dispose();
  }

  void _onCartChanged() {
    setState(() {});
    unawaited(_requote());
  }

  /// Hỏi server tạm tính lại giỏ. [tryCode] = mã khách vừa bấm Áp dụng.
  Future<void> _requote({String? tryCode}) async {
    final seq = ++_seq;
    final items = _cart.items;
    if (items.isEmpty) {
      setState(() {
        _quote = null;
        _quoting = false;
        _unavailable = {};
      });
      return;
    }
    final code = tryCode ?? _appliedCode;
    setState(() => _quoting = true);
    try {
      final quote = await fetchQuote(widget.api, items, voucherCode: code);
      if (!mounted || seq != _seq) return;
      setState(() {
        _quote = quote;
        _quoting = false;
        _unavailable = {};
        _appliedCode = quote.voucherCode;
        if (tryCode != null) {
          _voucherError = null;
          _voucherField.text = quote.voucherCode ?? tryCode;
        }
      });
    } on ApiException catch (e) {
      if (!mounted || seq != _seq) return;
      final voucherMessage = switch (e.code) {
        'VOUCHER_INVALID' => e.message,
        'VALIDATION_FAILED' => e.fieldErrors['voucher_code'],
        _ => null,
      };
      if (code != null && voucherMessage != null) {
        // Mã không dùng được (sai, hết hạn, chưa đủ tiền...): bỏ mã, tính lại giỏ không mã.
        setState(() {
          _voucherError = voucherMessage;
          _appliedCode = null;
        });
        await _requote();
        return;
      }
      setState(() {
        _quoting = false;
        if (e.code == 'PRODUCT_UNAVAILABLE') {
          _unavailable = {
            for (final id in (e.details['product_ids'] as List?) ?? const [])
              if (id is int) id,
          };
          _quote = null;
        } else if (tryCode != null) {
          // Chưa hỏi được mã (mất mạng...): báo dưới ô, giữ số tiền đang có.
          _voucherError = e.message;
        } else {
          _quote = null;
        }
      });
    }
  }

  Future<void> _applyVoucher() async {
    final code = _voucherField.text.trim();
    if (code.isEmpty) {
      setState(() => _voucherError = 'Bạn nhập mã giảm giá nhé');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _applying = true);
    await _requote(tryCode: code);
    if (mounted) setState(() => _applying = false);
  }

  void _removeVoucher() {
    setState(() {
      _appliedCode = null;
      _voucherError = null;
      _voucherField.clear();
    });
    unawaited(_requote());
  }

  void _checkout() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => CheckoutScreen(
        api: widget.api,
        cart: _cart,
        voucherCode: _appliedCode,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final items = _cart.items;
    return Scaffold(
      appBar: AppBar(title: const Text(CartScreen.title)),
      body: items.isEmpty
          ? EmptyView(
              key: const Key('cart_empty'),
              message: 'Giỏ chưa có món',
              icon: Icons.shopping_bag_outlined,
              actionLabel: 'Xem thực đơn',
              onAction: () => Navigator.of(context).maybePop(),
            )
          : ListView(
              key: const Key('cart_body'),
              padding: const EdgeInsets.all(16),
              children: [
                for (var i = 0; i < items.length; i++) _line(context, i),
                const SizedBox(height: 8),
                _voucherBox(context),
              ],
            ),
      bottomNavigationBar: items.isEmpty ? null : _bottomBar(context),
    );
  }

  Widget _line(BuildContext context, int index) {
    final theme = Theme.of(context);
    final item = _cart.items[index];
    final quote = _quote;
    final lineTotal =
        quote != null && quote.lineTotals.length == _cart.items.length
        ? quote.lineTotals[index]
        : null;
    final soldOut = _unavailable.contains(item.productId);
    return Card(
      key: Key('cart_line_$index'),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.productName,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (soldOut)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text(
                      'Đã hết',
                      key: Key('cart_sold_out_$index'),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                TextButton(
                  key: Key('cart_remove_$index'),
                  onPressed: () => _cart.removeAt(index),
                  child: const Text('Xóa'),
                ),
              ],
            ),
            if (item.optionsLabel.isNotEmpty)
              Text(
                item.optionsLabel,
                key: Key('cart_options_$index'),
                style: theme.textTheme.bodyMedium,
              ),
            const SizedBox(height: 4),
            Row(
              children: [
                QuantityStepper(
                  quantity: item.quantity,
                  onRemove: item.quantity > minCartQuantity
                      ? () => _cart.setQuantity(index, item.quantity - 1)
                      : null,
                  onAdd: item.quantity < maxCartQuantity
                      ? () => _cart.setQuantity(index, item.quantity + 1)
                      : null,
                ),
                const Spacer(),
                if (lineTotal != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      formatPrice(lineTotal),
                      key: Key('cart_line_total_$index'),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _voucherBox(BuildContext context) {
    final applied = _appliedCode;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            key: const Key('voucher_field'),
            controller: _voucherField,
            enabled: applied == null && !_applying,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _applyVoucher(),
            decoration: InputDecoration(
              labelText: 'Mã giảm giá',
              hintText: 'Ví dụ GIAM20K',
              border: const OutlineInputBorder(),
              errorText: _voucherError,
              errorMaxLines: 3,
              helperText: applied == null ? null : 'Đã áp dụng mã $applied',
            ),
          ),
        ),
        const SizedBox(width: 8),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: applied == null
              ? FilledButton.tonal(
                  key: const Key('voucher_apply'),
                  // Theme cho nút rộng hết màn; nút này nằm cạnh ô nhập nên chỉ rộng vừa chữ.
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: _applying ? null : _applyVoucher,
                  child: _applying
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Áp dụng'),
                )
              : TextButton(
                  key: const Key('voucher_remove'),
                  onPressed: _removeVoucher,
                  child: const Text('Bỏ mã'),
                ),
        ),
      ],
    );
  }

  Widget _bottomBar(BuildContext context) {
    final theme = Theme.of(context);
    final quote = _quote;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (quote == null)
              Text(
                _quoting ? 'Đang tính tiền…' : 'Tổng tiền tính khi đặt',
                key: const Key('cart_total_pending'),
                style: theme.textTheme.bodyMedium,
              )
            else ...[
              _moneyRow('Tạm tính', formatPrice(quote.subtotal), 'subtotal'),
              if (quote.voucherDiscount > 0)
                _moneyRow(
                  'Giảm (${quote.voucherCode})',
                  '−${formatPrice(quote.voucherDiscount)}',
                  'voucher_discount',
                ),
              _moneyRow(
                'Tổng tiền',
                formatPrice(quote.total),
                'total',
                style: theme.textTheme.titleLarge,
              ),
            ],
            const SizedBox(height: 8),
            PrimaryButton(
              key: const Key('checkout_button'),
              label: 'Thanh toán',
              onPressed: _checkout,
            ),
          ],
        ),
      ),
    );
  }

  Widget _moneyRow(
    String label,
    String value,
    String key, {
    TextStyle? style,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(child: Text(label, style: style)),
        Text(value, key: Key('cart_$key'), style: style),
      ],
    ),
  );
}
