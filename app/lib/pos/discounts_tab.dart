// Mã giảm giá tại quầy (chủ quán): tạo, bật / tắt. Server kiểm mọi điều kiện khi bán.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';
import 'pos_models.dart';

class DiscountsTab extends StatefulWidget {
  const DiscountsTab({super.key, required this.api, required this.products});
  final ApiClient api;
  final List<PosProduct> products;

  @override
  State<DiscountsTab> createState() => _DiscountsTabState();
}

class _DiscountsTabState extends State<DiscountsTab> {
  List<dynamic> _items = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _run(Future<void> Function() job) async {
    try {
      await job();
      final data = await widget.api.get('/pos/admin/discounts');
      if (mounted) {
        setState(() {
          _items = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _load() => _run(() async {});

  String _describe(Map<String, dynamic> d) {
    final value = d['discount_type'] == 'percent'
        ? '${d['discount_value']}%'
        : formatPrice(d['discount_value']);
    final product = widget.products
        .where((p) => '${p.id}' == '${d['product_id']}')
        .firstOrNull;
    return [
      'Giảm $value${product == null ? ' hóa đơn' : ' món ${product.name}'}',
      '${d['starts_on']} → ${d['ends_on']}',
      if (d['from_time'] != null) '${d['from_time']}–${d['to_time']}',
      if (d['min_total'] > 0) 'từ ${formatPrice(d['min_total'])}',
      if (d['max_uses'] != null) 'tối đa ${d['max_uses']} lượt',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(12),
    children: [
      FilledButton(
        key: const Key('add_discount'),
        onPressed: () async {
          final saved = await showDialog<bool>(
            context: context,
            builder: (_) => _DiscountDialog(widget.api, widget.products),
          );
          if (saved == true && mounted) await _load();
        },
        child: const Text('Tạo mã giảm giá'),
      ),
      if (_error != null) Text(_error!),
      for (final d in _items)
        SwitchListTile(
          title: Text(d['code']),
          subtitle: Text(_describe(d)),
          value: d['is_active'],
          onChanged: (on) => _run(
            () => widget.api.send(
              'PATCH',
              '/pos/admin/discounts/${d['id']}',
              body: {'is_active': on},
            ),
          ),
        ),
    ],
  );
}

class _DiscountDialog extends StatefulWidget {
  const _DiscountDialog(this.api, this.products);
  final ApiClient api;
  final List<PosProduct> products;

  @override
  State<_DiscountDialog> createState() => _DiscountDialogState();
}

String _date(DateTime d) => d.toIso8601String().substring(0, 10);

class _DiscountDialogState extends State<_DiscountDialog> {
  final _code = TextEditingController();
  final _value = TextEditingController();
  final _min = TextEditingController();
  final _uses = TextEditingController();
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _starts = TextEditingController(text: _date(DateTime.now()));
  final _ends = TextEditingController(
    text: _date(DateTime.now().add(const Duration(days: 30))),
  );
  bool _percent = true;
  int? _productId;
  String? _error;

  @override
  void dispose() {
    for (final c in [_code, _value, _min, _uses, _from, _to, _starts, _ends]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _number(TextEditingController c) =>
      int.tryParse(c.text.trim().replaceAll('.', ''));

  Future<void> _save() async {
    try {
      await widget.api.post('/pos/admin/discounts', {
        'code': _code.text.trim(),
        'discount_type': _percent ? 'percent' : 'amount',
        'discount_value': _number(_value) ?? 0,
        'product_id': ?_productId,
        'min_total': _number(_min) ?? 0,
        'max_uses': ?_number(_uses),
        'starts_on': _starts.text.trim(),
        'ends_on': _ends.text.trim(),
        'from_time': _from.text.trim(),
        'to_time': _to.text.trim(),
      });
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Widget _field(String label, TextEditingController c, [String? key]) =>
      TextField(
        key: key == null ? null : Key(key),
        controller: c,
        decoration: InputDecoration(labelText: label),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Mã giảm giá mới'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _field('Mã (vd COM10)', _code, 'discount_code'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Theo %'),
                selected: _percent,
                onSelected: (_) => setState(() => _percent = true),
              ),
              ChoiceChip(
                label: const Text('Số tiền'),
                selected: !_percent,
                onSelected: (_) => setState(() => _percent = false),
              ),
            ],
          ),
          _field('Mức giảm', _value, 'discount_value'),
          Wrap(
            spacing: 6,
            children: [
              ChoiceChip(
                label: const Text('Cả hóa đơn'),
                selected: _productId == null,
                onSelected: (_) => setState(() => _productId = null),
              ),
              for (final p in widget.products)
                ChoiceChip(
                  label: Text(p.name),
                  selected: _productId == p.id,
                  onSelected: (_) => setState(() => _productId = p.id),
                ),
            ],
          ),
          _field('Hóa đơn tối thiểu (đồng)', _min),
          _field('Số lượt tối đa (bỏ trống: không giới hạn)', _uses),
          _field('Từ ngày (năm-tháng-ngày)', _starts),
          _field('Đến ngày', _ends),
          _field('Từ giờ (vd 10:00, bỏ trống: cả ngày)', _from),
          _field('Đến giờ (vd 12:30)', _to),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Đóng'),
      ),
      FilledButton(
        key: const Key('discount_save'),
        onPressed: _save,
        child: const Text('Lưu'),
      ),
    ],
  );
}
