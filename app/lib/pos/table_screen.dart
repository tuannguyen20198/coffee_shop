// Một bàn: các món đã gọi, đánh dấu đã bưng ra, gọi thêm, chuyển bàn, gộp bàn,
// tách hóa đơn, thu tiền.

import '../api_client.dart';
import '../models.dart';
import 'add_items_screen.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'pay_table_dialog.dart';
import 'pos_live.dart';
import 'pos_models.dart';
import 'split_dialog.dart';

class TableScreen extends StatefulWidget {
  const TableScreen({
    super.key,
    required this.api,
    required this.menu,
    required this.tableId,
    required this.canRemoveServed,
  });
  final ApiClient api;
  final PosMenu menu;
  final int tableId;
  final bool canRemoveServed;

  @override
  State<TableScreen> createState() => _TableScreenState();
}

class _TableScreenState extends State<TableScreen> {
  List<dynamic>? _tables;
  late int _id = widget.tableId; // đổi khi chuyển bàn
  String? _error;
  Timer? _timer;

  Map<String, dynamic>? get _table =>
      _tables?.where((t) => int.parse('${t['id']}') == _id).firstOrNull;

  @override
  void initState() {
    super.initState();
    _load();
    posChanges.addListener(_load);
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    posChanges.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await widget.api.get('/pos/tables') as List<dynamic>;
      if (mounted) {
        setState(() {
          _tables = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _run(Future<dynamic> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
    await _load();
  }

  Future<void> _addItems(String name) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => AddItemsScreen(
          api: widget.api,
          menu: widget.menu,
          tableId: _id,
          tableName: name,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _remove(Map<String, dynamic> item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Bỏ ${item['quantity']} × ${item['product_name']}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            key: const Key('remove_confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Bỏ món'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await _run(
        () => widget.api.delete('/pos/tables/$_id/items/${item['id']}'),
      );
    }
  }

  /// Chọn một bàn khác trong [tables]; null nếu bấm ra ngoài.
  Future<int?> _pickTable(
    String title,
    String key,
    List<dynamic> tables,
    String none,
  ) => showDialog<int>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(title),
      children: [
        if (tables.isEmpty)
          Padding(padding: const EdgeInsets.all(16), child: Text(none)),
        for (final t in tables)
          SimpleDialogOption(
            key: Key('${key}_${t['id']}'),
            onPressed: () => Navigator.pop(context, int.parse('${t['id']}')),
            child: Text('${t['name']}'),
          ),
      ],
    ),
  );

  Future<void> _move() async {
    final target = await _pickTable('Chuyển sang bàn', 'move_to', [
      for (final t in _tables!)
        if (t['order'] == null && t['is_hidden'] != true) t,
    ], 'Không còn bàn trống.');
    if (target == null || !mounted) return;
    await _run(() async {
      await widget.api.post('/pos/tables/$_id/move', {'to_table_id': target});
      _id = target;
    });
  }

  Future<void> _merge() async {
    final target = await _pickTable('Gộp vào bàn', 'merge_to', [
      for (final t in _tables!)
        if (t['order'] != null && int.parse('${t['id']}') != _id) t,
    ], 'Không có bàn nào khác đang có khách.');
    if (target == null || !mounted) return;
    await _run(() async {
      await widget.api.post('/pos/tables/$_id/merge', {'to_table_id': target});
      _id = target;
    });
  }

  /// Khách trả riêng: chọn món, hỏi server số tiền, thu; phần còn lại ở lại bàn.
  Future<void> _split(Map<String, dynamic> order) async {
    final items = await showDialog<List<Map<String, int>>>(
      context: context,
      builder: (_) => SplitDialog(items: order['items']),
    );
    if (items == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bill = await widget.api.post('/pos/tables/$_id/quote', {
        'items': items,
      });
      if (mounted) await _pay(order, items: items, total: bill['total']);
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      await _load();
    }
  }

  Future<void> _pay(
    Map<String, dynamic> order, {
    List<Map<String, int>>? items,
    int? total,
  }) async {
    final paid = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PayTableDialog(
        api: widget.api,
        menu: widget.menu,
        tableId: _id,
        total: total ?? order['total'],
        items: items,
        requestId: items == null ? null : PosCart().requestId,
      ),
    );
    if (!mounted) return;
    if (paid == null) return _load();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          '${paid['payment_method'] == 'debt' ? 'Đã ghi nợ' : 'Đã thu tiền'}'
          ' · ${paid['order_code']}',
        ),
        content: Text(
          'Tổng ${formatPrice(paid['total'])}\n'
          '${switch (paid['payment_method']) {
            'vietqr' => 'Đã nhận chuyển khoản',
            'debt' => 'Ghi nợ cho ${paid['customer_name']}',
            _ => 'Tiền thừa ${formatPrice(paid['change'])}',
          }}',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        actions: [
          FilledButton(
            key: const Key('paid_done'),
            onPressed: () => Navigator.pop(context),
            child: const Text('Xong'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (items == null) return Navigator.pop(context); // về sơ đồ bàn
    await _load();
    // Trả riêng mà hết món thì bàn trống, về sơ đồ bàn.
    if (mounted && _table?['order'] == null) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final table = _table;
    final order = table?['order'];
    return Scaffold(
      appBar: AppBar(
        title: Text(table?['name'] ?? 'Bàn'),
        actions: [
          if (order != null) ...[
            IconButton(
              key: const Key('table_split'),
              tooltip: 'Tách hóa đơn',
              onPressed: () => _split(order),
              icon: const Icon(Icons.call_split),
            ),
            IconButton(
              key: const Key('table_merge'),
              tooltip: 'Gộp bàn',
              onPressed: _merge,
              icon: const Icon(Icons.call_merge),
            ),
            IconButton(
              key: const Key('table_move'),
              tooltip: 'Chuyển bàn',
              onPressed: _move,
              icon: const Icon(Icons.swap_horiz),
            ),
          ],
        ],
      ),
      body: table == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Text(_error!),
            )
          : SafeArea(
              child: Column(
                children: [
                  if (_error != null) Text(_error!),
                  Expanded(
                    child: order == null
                        ? const Center(child: Text('Bàn trống'))
                        : ListView(
                            children: [
                              for (final i in order['items'])
                                CheckboxListTile(
                                  key: Key('served_${i['id']}'),
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  value: i['served'] == true,
                                  onChanged: (v) => _run(
                                    () => widget.api.send(
                                      'PATCH',
                                      '/pos/tables/$_id/items/${i['id']}',
                                      body: {'served': v},
                                    ),
                                  ),
                                  title: Text(
                                    '${i['quantity']} × ${i['product_name']}',
                                  ),
                                  subtitle: Text(
                                    [
                                      formatPrice(i['line_total']),
                                      for (final t in i['toppings'])
                                        '+ ${t['name']} ×${t['quantity']}',
                                      ?i['note'],
                                      i['served'] == true
                                          ? 'đã ra'
                                          : 'đang làm',
                                    ].join(' · '),
                                  ),
                                  // Món đã bưng ra chỉ chủ quán bỏ được.
                                  secondary:
                                      widget.canRemoveServed ||
                                          i['served'] != true
                                      ? IconButton(
                                          key: Key('remove_${i['id']}'),
                                          tooltip: 'Bỏ món',
                                          onPressed: () => _remove(i),
                                          icon: const Icon(Icons.close),
                                        )
                                      : null,
                                ),
                            ],
                          ),
                  ),
                  if (order != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        'Tổng: ${formatPrice(order['total'])}',
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonal(
                            key: const Key('table_add'),
                            onPressed: () => _addItems(table['name']),
                            child: Text(order == null ? 'Gọi món' : 'Gọi thêm'),
                          ),
                        ),
                        if (order != null) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton(
                              key: const Key('table_pay'),
                              onPressed: () => _pay(order),
                              child: const Text('Thu tiền'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
