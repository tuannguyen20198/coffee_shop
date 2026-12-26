// Giỏ hàng và đặt món: đến lấy hoặc giao tận nơi, tên, số điện thoại, giờ, mã
// giảm giá. Trả tiền khi nhận món. Phí giao và tổng tiền do server tính.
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
    this.delivery,
  });
  final ApiClient api;
  final OrderStore store;
  final PosCart cart;
  final List<PosTopping> toppings;
  final List<String> slots;

  /// Cài đặt giao hàng từ thực đơn: {enabled, fee, free_from}.
  final Map<String, dynamic>? delivery;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _note = TextEditingController();
  final _code = TextEditingController();
  final _address = TextEditingController();
  late String? _time = widget.slots.firstOrNull;
  bool _delivery = false;
  int? _zoneId; // khu giao đã chọn (khi quán chia khu)
  List<dynamic> get _zones => widget.delivery?['zones'] ?? const [];
  bool get _needsZone => _delivery && _zones.isNotEmpty && _zoneId == null;
  Map<String, dynamic>? _quote; // tiền giảm, phí giao, tổng do server tính
  int _quoteNo = 0; // bỏ câu trả lời của lần hỏi cũ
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
    _address.dispose();
    super.dispose();
  }

  void _cartChanged() {
    setState(() => _quote = null);
    _quoteNo++;
    // Giao tận nơi: phí đổi theo tiền món nên hỏi lại ngay.
    if (_delivery && widget.cart.lines.isNotEmpty) _requote();
  }

  void _applyCode() {
    final code = _code.text.trim().toUpperCase();
    if (code == (widget.cart.discountCode ?? '')) return;
    widget.cart.discountCode = code.isEmpty ? null : code;
    widget.cart.changed();
  }

  Future<void> _check() async {
    _applyCode();
    await _requote();
  }

  Future<void> _requote() async {
    if (_needsZone) return; // chưa chọn khu thì chưa có phí
    final no = ++_quoteNo;
    setState(() => _error = null);
    try {
      final data = await widget.api.post('/shop/quote', {
        ...widget.cart.toJson(),
        if (_delivery) 'delivery': true,
        if (_delivery) 'zone_id': ?_zoneId,
      });
      if (mounted && no == _quoteNo) setState(() => _quote = data);
    } on ApiException catch (e) {
      if (mounted && no == _quoteNo) setState(() => _error = e.message);
    }
  }

  void _setDelivery(bool value) {
    setState(() {
      _delivery = value;
      _quote = null;
    });
    _quoteNo++;
    if (value) _requote();
  }

  Future<void> _place() async {
    if (_busy) return;
    final phone = _phone.text.replaceAll(RegExp(r'[\s.]'), '');
    if (_name.text.trim().isEmpty || !RegExp(r'^0\d{9}$').hasMatch(phone)) {
      setState(() => _error = 'Cần nhập tên và số điện thoại 10 số.');
      return;
    }
    if (_delivery && _address.text.trim().isEmpty) {
      setState(() => _error = 'Cần nhập địa chỉ giao.');
      return;
    }
    if (_needsZone) {
      setState(() => _error = 'Chọn khu vực giao.');
      return;
    }
    _applyCode();
    // Đơn giao phải cho khách thấy tổng có phí trước rồi mới đặt.
    if (_delivery && _quote == null) {
      await _requote();
      return;
    }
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
        if (_delivery) 'delivery_address': _address.text.trim(),
        if (_delivery) 'expected_total': _quote!['total'],
        if (_delivery) 'zone_id': ?_zoneId,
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
        // Phí hoặc giá vừa đổi: lấy tổng mới cho khách xem.
        if (e.code == 'TOTAL_CHANGED') {
          await _requote();
          if (mounted) setState(() => _error = e.message);
        }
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
          if (_quote case final q?) ...[
            if (q['discount'] != 0) Text('Giảm ${formatPrice(q['discount'])}'),
            if (_delivery)
              Text('Phí giao: ${formatPrice(q['delivery_fee'] ?? 0)}'),
            Text(
              'Tổng cộng: ${formatPrice(q['total'])}',
              key: const Key('shop_total'),
              style: theme.textTheme.titleLarge,
            ),
          ],
          if (widget.delivery?['enabled'] == true) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  key: const Key('shop_pickup'),
                  label: const Text('Đến lấy'),
                  selected: !_delivery,
                  onSelected: (_) => _setDelivery(false),
                ),
                ChoiceChip(
                  key: const Key('shop_delivery'),
                  label: const Text('Giao tận nơi'),
                  selected: _delivery,
                  onSelected: (_) => _setDelivery(true),
                ),
              ],
            ),
            if (_delivery) ...[
              Text(
                [
                  if (_zones.isEmpty)
                    'Phí giao ${formatPrice(widget.delivery!['fee'])}'
                  else
                    'Chọn khu vực giao',
                  if (widget.delivery!['free_from'] != null)
                    'miễn phí cho đơn từ ${formatPrice(widget.delivery!['free_from'])}',
                ].join(', '),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final z in _zones)
                    ChoiceChip(
                      key: Key('zone_${z['id']}'),
                      label: Text('${z['name']} · ${formatPrice(z['fee'])}'),
                      selected: _zoneId == int.parse('${z['id']}'),
                      onSelected: (_) {
                        setState(() {
                          _zoneId = int.parse('${z['id']}');
                          _quote = null;
                        });
                        _requote();
                      },
                    ),
                ],
              ),
              field(_address, 'shop_address', 'Địa chỉ giao'),
            ],
          ],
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
          Text(
            _delivery ? 'Giờ muốn nhận' : 'Giờ đến lấy',
            style: theme.textTheme.titleMedium,
          ),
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
          Text(
            'Trả tiền khi ${_delivery ? 'nhận' : 'đến lấy'} món: '
            'tiền mặt hoặc chuyển khoản.',
          ),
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
