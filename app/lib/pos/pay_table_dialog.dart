// Thu tiền một bàn: mã giảm giá, tiền mặt (chọn tiền khách đưa) hoặc chuyển khoản.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';
import 'debtor_dialog.dart';
import 'loyalty_button.dart';
import 'pos_models.dart';

class PayTableDialog extends StatefulWidget {
  const PayTableDialog({
    super.key,
    required this.api,
    required this.menu,
    required this.tableId,
    required this.total,
    this.items,
    this.requestId,
  });
  final ApiClient api;
  final PosMenu menu;
  final int tableId;
  final int total; // tổng server trả, chưa giảm

  /// Phần trả riêng [{id, quantity}]; null là thu cả bàn.
  final List<Map<String, int>>? items;
  final String? requestId; // bấm lại khi mạng chậm không thu hai lần

  @override
  State<PayTableDialog> createState() => _PayTableDialogState();
}

class _PayTableDialogState extends State<PayTableDialog> {
  late int _total = widget.total;
  String? _code;
  LoyaltyChoice _customer = (phone: null, redeem: false);
  bool _busy = false;
  String? _error;

  Map<String, Object> _extra(LoyaltyChoice c) => {
    'phone': ?c.phone,
    if (c.redeem) 'redeem': true,
  };

  /// Đổi mã hoặc đổi điểm: hỏi server số phải thu rồi mới nhận lựa chọn.
  Future<void> _requote(String? code, LoyaltyChoice customer) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await widget.api.post(
        '/pos/tables/${widget.tableId}/quote',
        {'discount_code': ?code, 'items': ?widget.items, ..._extra(customer)},
      );
      if (mounted) {
        setState(() {
          _code = code;
          _customer = customer;
          _total = data['total'];
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _debt() async {
    final debtor = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => DebtorDialog(api: widget.api, total: _total),
    );
    if (debtor != null && mounted) await _submit('debt', null, debtor);
  }

  Future<void> _submit(
    String method, [
    int? cash,
    Map<String, String> debtor = const {},
  ]) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final order = await widget.api.post('/pos/tables/${widget.tableId}/pay', {
        'payment_method': method,
        'expected_total': _total,
        'cash_received': ?cash,
        'discount_code': ?_code,
        'items': ?widget.items,
        'request_id': ?widget.requestId,
        ..._extra(_customer),
        ...debtor,
      });
      if (mounted) Navigator.pop(context, order as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (!mounted) return;
      // Bàn vừa gọi thêm: server báo số mới, hỏi lại khách rồi bấm lần nữa.
      setState(() {
        _busy = false;
        _error = e.message;
        _total = e.details['total'] ?? _total;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final qr = widget.menu.qrImageUrl;
    return AlertDialog(
      title: Text('Thu ${formatPrice(_total)}', key: const Key('pay_total')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.menu.discountCodes.isNotEmpty)
              Wrap(
                spacing: 8,
                children: [
                  for (final c in widget.menu.discountCodes)
                    FilterChip(
                      label: Text(c),
                      selected: _code == c,
                      onSelected: _busy
                          ? null
                          : (on) => _requote(on ? c : null, _customer),
                    ),
                ],
              ),
            if (widget.menu.loyaltyEnabled)
              LoyaltyButton(
                api: widget.api,
                value: _customer,
                onChanged: _busy ? null : (c) => _requote(_code, c),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  key: const Key('pay_cash_exact'),
                  onPressed: _busy ? null : () => _submit('cash', _total),
                  child: const Text('Đưa đúng tiền'),
                ),
                for (final bill in const [50000, 100000, 200000, 500000])
                  if (bill > _total)
                    FilledButton.tonal(
                      key: Key('pay_cash_$bill'),
                      onPressed: _busy ? null : () => _submit('cash', bill),
                      child: Text(formatPrice(bill)),
                    ),
              ],
            ),
            const Divider(height: 24),
            if (qr != null)
              Image.network(
                qr,
                width: 200,
                height: 200,
                webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                errorBuilder: (_, _, _) =>
                    const Text('Không tải được ảnh QR, dùng mã in ở quầy.'),
              ),
            OutlinedButton(
              key: const Key('pay_transfer'),
              onPressed: _busy ? null : () => _submit('vietqr'),
              child: const Text('Đã nhận chuyển khoản'),
            ),
            const Text(
              'Chỉ bấm khi app ngân hàng báo tiền đã vào.',
              textAlign: TextAlign.center,
            ),
            if (widget.menu.permissions.contains('debt_sell'))
              TextButton(
                key: const Key('pay_debt'),
                onPressed: _busy || _customer.redeem ? null : _debt,
                child: const Text('Ghi nợ'),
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
