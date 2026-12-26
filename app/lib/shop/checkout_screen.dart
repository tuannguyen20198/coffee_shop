// Giỏ hàng và đặt món: tên, số điện thoại, giờ lấy, mã giảm giá. Trả tiền khi đến lấy.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';
import '../pos/pos_models.dart';
import '../pos/product_widgets.dart';
import 'order_store.dart';
import 'track_screen.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({
    super.key,
    required this.api,
    required this.store,
    required this.cart,
    required this.toppings,
    required this.slots,
  });
  final ApiClient api;
  final OrderStore store;
  final PosCart cart;
  final List<PosTopping> toppings;
  final List<String> slots;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _note = TextEditingController();
  final _code = TextEditingController();
  late String? _time = widget.slots.firstOrNull;
  String? _quote; // tiền sau giảm do server tính
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _code.text = widget.cart.discountCode ?? '';
    widget.cart.addListener(_cartChanged);
  }

  @override
  void dispose() {
    widget.cart.removeListener(_cartChanged);
    _name.dispose();
    _phone.dispose();
    _note.dispose();
    _code.dispose();
    super.dispose();
  }

  void _cartChanged() => setState(() => _quote = null);

  void _applyCode() {
    final code = _code.text.trim().toUpperCase();
    if (code == (widget.cart.discountCode ?? '')) return;
    widget.cart.discountCode = code.isEmpty ? null : code;
    widget.cart.changed();
  }

  Future<void> _check() async {
    _applyCode();
    setState(() => _error = null);
    try {
      final data = await widget.api.post('/shop/quote', widget.cart.toJson());
      if (mounted) {
        setState(
          () => _quote =
              'Giảm ${formatPrice(data['discount'])}, còn ${formatPrice(data['total'])}',
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _place() async {
    if (_busy) return;
    final phone = _phone.text.replaceAll(RegExp(r'[\s.]'), '');
    if (_name.text.trim().isEmpty || !RegExp(r'^0\d{9}$').hasMatch(phone)) {
      setState(() => _error = 'Cần nhập tên và số điện thoại 10 số.');
      return;
    }
    _applyCode();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final order = await widget.api.post('/shop/orders', {
        'request_id': widget.cart.requestId,
        ...widget.cart.toJson(),
        'customer_name': _name.text.trim(),
        'phone': phone,
        'pickup_time': _time,
        if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
      });
      final String code = order['order_code'];
      await widget.store.add((code: code, phone: phone));
      if (!mounted) return;
      widget.cart.removeListener(_cartChanged);
      widget.cart.clear();
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) => TrackScreen(
            api: widget.api,
            code: code,
            phone: phone,
            justPlaced: true,
          ),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cart = widget.cart;
    Widget field(
      TextEditingController c,
      String key,
      String label, {
      TextInputType? type,
    }) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TextField(
        key: Key(key),
        controller: c,
        keyboardType: type,
        decoration: InputDecoration(labelText: label),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Giỏ hàng')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final line in cart.lines)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(line.product.name),
              subtitle: Text(
                [
                  formatPrice(line.total),
                  if (!line.plain) line.description,
                ].join('\n'),
              ),
              onTap: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => LineSheet(cart, line, widget.toppings),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Bớt',
                    onPressed: () => cart.setQuantity(line, line.quantity - 1),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text('${line.quantity}', style: theme.textTheme.titleLarge),
                  IconButton(
                    tooltip: 'Thêm',
                    onPressed: () => cart.setQuantity(line, line.quantity + 1),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ),
          Text(
            'Tạm tính: ${formatPrice(cart.total)}',
            style: theme.textTheme.titleLarge,
          ),
          if (_quote != null) Text(_quote!, style: theme.textTheme.titleLarge),
          Row(
            children: [
              Expanded(child: field(_code, 'shop_code', 'Mã giảm giá')),
              TextButton(onPressed: _check, child: const Text('Áp mã')),
            ],
          ),
          field(_name, 'shop_name', 'Tên của bạn'),
          field(
            _phone,
            'shop_phone',
            'Số điện thoại',
            type: TextInputType.phone,
          ),
          const SizedBox(height: 12),
          Text('Giờ đến lấy', style: theme.textTheme.titleMedium),
          if (widget.slots.isEmpty)
            const Text('Hôm nay quán không còn nhận đơn online.'),
          Wrap(
            spacing: 8,
            children: [
              for (final s in widget.slots)
                ChoiceChip(
                  key: Key('slot_$s'),
                  label: Text(s),
                  selected: _time == s,
                  onSelected: (_) => setState(() => _time = s),
                ),
            ],
          ),
          field(_note, 'shop_note', 'Ghi chú cho quán'),
          const SizedBox(height: 12),
          const Text('Trả tiền khi đến lấy: tiền mặt hoặc chuyển khoản.'),
          if (_error != null)
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('shop_place'),
            onPressed: _busy || _time == null || cart.lines.isEmpty
                ? null
                : _place,
            child: const Text('Đặt hàng'),
          ),
        ],
      ),
    );
  }
}
