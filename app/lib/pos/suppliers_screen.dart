// Nhập hàng và công nợ nhà cung cấp. Tổng tiền, số còn nợ do server tính.
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';
import 'date_stepper.dart';
import 'form_dialog.dart';

const _methods = {
  'drawer': 'Tiền trong ngăn kéo',
  'cash': 'Tiền mặt ngoài',
  'vietqr': 'Chuyển khoản',
};

/// Mã riêng cho mỗi lần ghi, để bấm lại khi mạng chậm không ghi hai lần.
String _newId() {
  final r = Random.secure();
  return List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
}

int? _money(String text) => int.tryParse(text.trim().replaceAll('.', ''));

Widget _methodChips(String selected, ValueChanged<String> onChanged) => Wrap(
  spacing: 8,
  children: [
    for (final m in _methods.entries)
      ChoiceChip(
        key: Key('method_${m.key}'),
        label: Text(m.value),
        selected: selected == m.key,
        onSelected: (_) => onChanged(m.key),
      ),
  ],
);

class SuppliersScreen extends StatefulWidget {
  const SuppliersScreen({super.key, required this.api});
  final ApiClient api;

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  List<dynamic>? _suppliers;
  List<dynamic> _purchases = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final suppliers = await widget.api.get('/pos/admin/suppliers');
      final purchases = await widget.api.get('/pos/admin/purchases');
      if (mounted) {
        setState(() {
          _suppliers = suppliers;
          _purchases = purchases;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    if (mounted) await _load();
  }

  Future<void> _addSupplier() async {
    final saved = await showFormDialog(
      context,
      title: 'Thêm nhà cung cấp',
      fields: {
        'name': ('Tên', ''),
        'phone': ('Số điện thoại', ''),
        'note': ('Ghi chú', ''),
      },
      onSave: (v) => widget.api.post('/pos/admin/suppliers', v),
    );
    if (saved && mounted) await _load();
  }

  Future<void> _cancel(Map<String, dynamic> p) async {
    final saved = await showFormDialog(
      context,
      title: 'Hủy phiếu ${formatPrice(p['total'])}? Kho trừ lại.',
      fields: {'reason': ('Lý do', '')},
      onSave: (v) =>
          widget.api.post('/pos/admin/purchases/${p['id']}/cancel', v),
    );
    if (saved && mounted) await _load();
  }

  Widget _purchaseTab(List<dynamic> suppliers) => ListView(
    children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: FilledButton(
          key: const Key('add_purchase'),
          onPressed: () => _open(
            _PurchaseForm(
              api: widget.api,
              suppliers: [
                for (final s in suppliers)
                  if (s['is_hidden'] != true) s,
              ],
            ),
          ),
          child: const Text('Thêm phiếu nhập'),
        ),
      ),
      for (final p in _purchases)
        ListTile(
          key: Key('purchase_${p['id']}'),
          title: Text(
            '${p['purchased_on']} · ${p['supplier_name'] ?? 'Mua lẻ'}'
            '${p['cancelled_at'] == null ? '' : ' · ĐÃ HỦY'}',
          ),
          subtitle: Text(
            [
              [
                for (final i in p['items'])
                  '${i['name']} ${i['quantity']} ${i['unit']}',
              ].join(', '),
              'Đã trả ${formatPrice(p['paid'])}',
              ?p['cancel_reason'],
              ?p['note'],
            ].join('\n'),
          ),
          trailing: Text(
            formatPrice(p['total']),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          // Nhập nhầm thì chạm vào để hủy.
          onTap: p['cancelled_at'] == null ? () => _cancel(p) : null,
        ),
    ],
  );

  Widget _supplierTab(List<dynamic> suppliers) => ListView(
    children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: FilledButton(
          key: const Key('add_supplier'),
          onPressed: _addSupplier,
          child: const Text('Thêm nhà cung cấp'),
        ),
      ),
      ListTile(
        title: Text(
          'Quán còn nợ: ${formatPrice(suppliers.fold<int>(0, (sum, s) => sum + (s['balance'] as int)))}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
      for (final s in suppliers)
        ListTile(
          key: Key('supplier_${s['id']}'),
          title: Text(
            '${s['name']}${s['is_hidden'] == true ? ' · đã ẩn' : ''}',
          ),
          subtitle: Text([?s['phone'], ?s['note']].join(' · ')),
          trailing: Text(
            formatPrice(s['balance']),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          onTap: () => _open(
            _SupplierDetail(api: widget.api, id: int.parse('${s['id']}')),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final suppliers = _suppliers;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Nhập hàng'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Phiếu nhập'),
              Tab(text: 'Nhà cung cấp'),
            ],
          ),
        ),
        body: _error != null
            ? Center(child: Text(_error!))
            : suppliers == null
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [_purchaseTab(suppliers), _supplierTab(suppliers)],
              ),
      ),
    );
  }
}

class _Row {
  int? ingredientId;
  final quantity = TextEditingController();
  final price = TextEditingController();
  void dispose() {
    quantity.dispose();
    price.dispose();
  }
}

class _PurchaseForm extends StatefulWidget {
  const _PurchaseForm({required this.api, required this.suppliers});
  final ApiClient api;
  final List<dynamic> suppliers;

  @override
  State<_PurchaseForm> createState() => _PurchaseFormState();
}

class _PurchaseFormState extends State<_PurchaseForm> {
  final _requestId = _newId();
  final _date = TextEditingController(text: isoDay(DateTime.now()));
  final _paid = TextEditingController();
  final _note = TextEditingController();
  final _rows = [_Row()];
  List<dynamic> _ingredients = [];
  int? _supplierId;
  bool _full = true; // trả đủ
  String _method = 'drawer';
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadIngredients();
  }

  Future<void> _loadIngredients() async {
    try {
      final data = await widget.api.get('/pos/admin/ingredients');
      if (mounted) setState(() => _ingredients = data);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  void dispose() {
    _date.dispose();
    _paid.dispose();
    _note.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final items = <Map<String, Object>>[];
    for (final r in _rows) {
      final quantity = parseAmount(r.quantity.text);
      final price = _money(r.price.text);
      if (r.ingredientId == null || quantity == null || price == null) {
        setState(
          () => _error = 'Mỗi dòng cần nguyên liệu, số lượng và đơn giá.',
        );
        return;
      }
      items.add({
        'ingredient_id': r.ingredientId!,
        'quantity': quantity,
        'unit_price': price,
      });
    }
    final paid = _full ? null : _money(_paid.text);
    if (!_full && paid == null) {
      setState(() => _error = 'Nhập số tiền trả trước (0 nếu chưa trả).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.post('/pos/admin/purchases', {
        'request_id': _requestId,
        'supplier_id': _supplierId,
        'purchased_on': _date.text.trim(),
        'items': items,
        'paid': ?paid,
        if (paid != 0) 'method': _method,
        'note': _note.text.trim(),
      });
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  Widget _row(int i) {
    final r = _rows[i];
    final unit = [
      for (final g in _ingredients)
        if ('${g['id']}' == '${r.ingredientId}') g['unit'],
    ].firstOrNull;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final g in _ingredients)
                  ChoiceChip(
                    key: Key('item_${i}_${g['id']}'),
                    label: Text('${g['name']}'),
                    selected: '${g['id']}' == '${r.ingredientId}',
                    onSelected: (_) => setState(
                      () => r.ingredientId = int.parse('${g['id']}'),
                    ),
                  ),
              ],
            ),
            TextField(
              key: Key('quantity_$i'),
              controller: r.quantity,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Số lượng${unit == null ? '' : ' ($unit)'}',
              ),
            ),
            TextField(
              key: Key('price_$i'),
              controller: r.price,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Giá mỗi ${unit ?? 'đơn vị'} (đồng)',
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Phiếu nhập hàng')),
    body: ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text('Nhà cung cấp'),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Mua lẻ'),
              selected: _supplierId == null,
              onSelected: (_) => setState(() => _supplierId = null),
            ),
            for (final s in widget.suppliers)
              ChoiceChip(
                key: Key('pick_supplier_${s['id']}'),
                label: Text('${s['name']}'),
                selected: '${s['id']}' == '$_supplierId',
                onSelected: (_) =>
                    setState(() => _supplierId = int.parse('${s['id']}')),
              ),
          ],
        ),
        TextField(
          controller: _date,
          decoration: const InputDecoration(
            labelText: 'Ngày mua (năm-tháng-ngày)',
          ),
        ),
        const SizedBox(height: 8),
        if (_ingredients.isEmpty)
          const Text('Chưa có nguyên liệu: thêm ở Kho và lợi nhuận trước.'),
        for (var i = 0; i < _rows.length; i++) _row(i),
        TextButton.icon(
          key: const Key('add_row'),
          onPressed: () => setState(() => _rows.add(_Row())),
          icon: const Icon(Icons.add),
          label: const Text('Thêm dòng'),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Trả đủ'),
              selected: _full,
              onSelected: (_) => setState(() => _full = true),
            ),
            ChoiceChip(
              key: const Key('pay_part'),
              label: const Text('Còn nợ'),
              selected: !_full,
              onSelected: (_) => setState(() => _full = false),
            ),
          ],
        ),
        if (!_full)
          TextField(
            key: const Key('paid'),
            controller: _paid,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Trả trước (đồng, 0 nếu chưa trả)',
            ),
          ),
        const SizedBox(height: 8),
        const Text('Trả bằng'),
        _methodChips(_method, (m) => setState(() => _method = m)),
        TextField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'Ghi chú'),
        ),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('save_purchase'),
          onPressed: _busy ? null : _save,
          child: const Text('Lưu phiếu'),
        ),
      ],
    ),
  );
}

class _SupplierDetail extends StatefulWidget {
  const _SupplierDetail({required this.api, required this.id});
  final ApiClient api;
  final int id;

  @override
  State<_SupplierDetail> createState() => _SupplierDetailState();
}

class _SupplierDetailState extends State<_SupplierDetail> {
  Map<String, dynamic>? _supplier;
  String? _error;

  @override
  void initState() {
    super.initState();
    _run(() async {});
  }

  Future<void> _run(Future<void> Function() job) async {
    String? error;
    try {
      await job();
    } on ApiException catch (e) {
      error = e.message;
    }
    try {
      final data = await widget.api.get('/pos/admin/suppliers/${widget.id}');
      if (mounted) {
        setState(() {
          _supplier = data;
          _error = error;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _pay(int balance) async {
    var typed = '$balance';
    var method = 'drawer';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('Trả nợ'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  key: const Key('pay_amount'),
                  initialValue: typed,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Số tiền (đồng)',
                  ),
                  onChanged: (v) => typed = v,
                ),
                const SizedBox(height: 8),
                _methodChips(method, (m) => setDialog(() => method = m)),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Đóng'),
            ),
            FilledButton(
              key: const Key('pay_save'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Trả'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final requestId = _newId();
    await _run(
      () => widget.api.post('/pos/admin/suppliers/${widget.id}/pay', {
        'request_id': requestId,
        'amount': _money(typed) ?? -1,
        'method': method,
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _supplier;
    return Scaffold(
      appBar: AppBar(title: Text('${s?['name'] ?? 'Nhà cung cấp'}')),
      body: s == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Text(_error!),
            )
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text(
                  'Còn nợ ${formatPrice(s['balance'])}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if ((s['balance'] as int) > 0)
                  FilledButton(
                    key: const Key('pay_supplier'),
                    onPressed: () => _pay(s['balance']),
                    child: const Text('Trả nợ'),
                  ),
                TextButton(
                  onPressed: () => _run(
                    () => widget.api.send(
                      'PATCH',
                      '/pos/admin/suppliers/${widget.id}',
                      body: {'is_hidden': s['is_hidden'] != true},
                    ),
                  ),
                  child: Text(
                    s['is_hidden'] == true ? 'Dùng lại' : 'Ẩn nhà cung cấp',
                  ),
                ),
                for (final p in s['payments'])
                  ListTile(
                    title: Text(
                      '${p['time']} · ${_methods[p['method']]}'
                      '${p['purchase_id'] == null ? '' : ' (lúc nhập)'}',
                    ),
                    trailing: Text(formatPrice(p['amount'])),
                  ),
              ],
            ),
    );
  }
}
