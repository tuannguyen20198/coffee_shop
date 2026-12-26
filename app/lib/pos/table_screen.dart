// Một bàn: các món đã gọi, đánh dấu đã bưng ra, gọi thêm, chuyển bàn, thu tiền.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';
import 'add_items_screen.dart';
import 'pay_table_dialog.dart';
import 'pos_models.dart';

class TableScreen extends StatefulWidget {
  const TableScreen({
    super.key,
    required this.api,
    required this.menu,
    required this.tableId,
    required this.isOwner,
  });
  final ApiClient api;
  final PosMenu menu;
  final int tableId;
  final bool isOwner;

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
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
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

  Future<void> _move() async {
    final empty = [
      for (final t in _tables!)
        if (t['order'] == null && t['is_hidden'] != true) t,
    ];
    final target = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Chuyển sang bàn'),
        children: [
          if (empty.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Không còn bàn trống.'),
            ),
          for (final t in empty)
            SimpleDialogOption(
              key: Key('move_to_${t['id']}'),
              onPressed: () => Navigator.pop(context, int.parse('${t['id']}')),
              child: Text('${t['name']}'),
            ),
        ],
      ),
    );
    if (target == null || !mounted) return;
    await _run(() async {
      await widget.api.post('/pos/tables/$_id/move', {'to_table_id': target});
      _id = target;
    });
  }

  Future<void> _pay(Map<String, dynamic> order) async {
    final paid = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PayTableDialog(
        api: widget.api,
        menu: widget.menu,
        tableId: _id,
        total: order['total'],
      ),
    );
    if (!mounted) return;
    if (paid == null) return _load();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Đã thu tiền · ${paid['order_code']}'),
        content: Text(
          'Tổng ${formatPrice(paid['total'])}\n'
          '${paid['payment_method'] == 'vietqr' ? 'Đã nhận chuyển khoản' : 'Tiền thừa ${formatPrice(paid['change'])}'}',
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
    if (mounted) Navigator.pop(context); // về sơ đồ bàn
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
          if (order != null)
            IconButton(
              key: const Key('table_move'),
              tooltip: 'Chuyển bàn',
              onPressed: _move,
              icon: const Icon(Icons.swap_horiz),
            ),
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
                                      widget.isOwner || i['served'] != true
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
