// Sơ đồ bàn: bàn trống / đang có khách, số tiền, số món chưa bưng ra. Tự tải lại mỗi 10 giây.

import '../api_client.dart';
import '../models.dart';

import 'dart:async';

import 'form_dialog.dart';

import 'package:material_ui/material_ui.dart';

import 'pos_live.dart';
import 'pos_models.dart';
import 'table_qr_screen.dart';
import 'table_requests.dart';
import 'table_screen.dart';

class TablesScreen extends StatefulWidget {
  const TablesScreen({
    super.key,
    required this.api,
    required this.menu,
    required this.isOwner,
    required this.canRemoveServed,
  });
  final ApiClient api;
  final PosMenu menu;
  final bool isOwner; // được quản lý danh sách bàn
  final bool canRemoveServed;

  @override
  State<TablesScreen> createState() => _TablesScreenState();
}

class _TablesScreenState extends State<TablesScreen> {
  List<dynamic>? _tables;
  List<dynamic> _requests = const [];
  String? _error;
  Timer? _timer;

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
      final asked = await widget.api.get('/pos/table-requests');
      if (mounted) {
        setState(() {
          _requests = asked is List ? asked : const [];
          _tables = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _open(Map<String, dynamic> table) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => TableScreen(
          api: widget.api,
          menu: widget.menu,
          tableId: int.parse('${table['id']}'),
          canRemoveServed: widget.canRemoveServed,
        ),
      ),
    );
    if (mounted) await _load();
  }

  // Chủ quán: thêm bàn (table = null), đổi tên, ẩn / hiện.
  Future<void> _edit([Map<String, dynamic>? table]) async {
    final saved = await showFormDialog(
      context,
      title: table == null ? 'Thêm bàn' : 'Đổi tên bàn',
      fields: {'name': ('Tên bàn', table?['name'] ?? '')},
      onSave: (v) async => widget.api.send(
        table == null ? 'POST' : 'PATCH',
        table == null
            ? '/pos/admin/tables'
            : '/pos/admin/tables/${table['id']}',
        body: {'name': v['name']},
      ),
    );
    if (saved && mounted) await _load();
  }

  Future<void> _setHidden(Map<String, dynamic> table, bool hidden) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.api.send(
        'PATCH',
        '/pos/admin/tables/${table['id']}',
        body: {'is_hidden': hidden},
      );
      await _load();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  void _manage(Map<String, dynamic> table) => showModalBottomSheet<void>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.edit),
            title: Text('Đổi tên ${table['name']}'),
            onTap: () {
              Navigator.pop(sheet);
              _edit(table);
            },
          ),
          ListTile(
            leading: const Icon(Icons.visibility_off),
            title: Text(table['is_hidden'] == true ? 'Dùng lại bàn' : 'Ẩn bàn'),
            onTap: () {
              Navigator.pop(sheet);
              _setHidden(table, table['is_hidden'] != true);
            },
          ),
        ],
      ),
    ),
  );

  Widget _tile(Map<String, dynamic> t) {
    final colors = Theme.of(context).colorScheme;
    final order = t['order'];
    final hidden = t['is_hidden'] == true;
    final waiting = order == null
        ? 0
        : (order['items'] as List).where((i) => i['served'] != true).length;
    return Card(
      margin: EdgeInsets.zero,
      color: order != null
          ? colors.secondaryContainer
          : hidden
          ? colors.surfaceContainerHighest
          : null,
      child: InkWell(
        key: Key('table_${t['id']}'),
        onTap: hidden ? null : () => _open(t),
        onLongPress: widget.isOwner ? () => _manage(t) : null,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              order == null ? Icons.table_restaurant_outlined : Icons.groups,
              color: colors.primary,
            ),
            Text(
              '${t['name']}',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            Text(
              hidden
                  ? 'Đang ẩn'
                  : order == null
                  ? 'Trống'
                  : formatPrice(order['total']),
            ),
            if (waiting > 0)
              Text(
                '$waiting món chưa ra',
                style: TextStyle(color: colors.error),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tables = _tables;
    final shown = [
      for (final t in tables ?? [])
        if (widget.isOwner || t['is_hidden'] != true) t,
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bàn'),
        actions: [
          if (widget.isOwner)
            IconButton(
              key: const Key('table_qr'),
              tooltip: 'Mã QR gọi món',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => TableQrScreen(api: widget.api),
                ),
              ),
              icon: const Icon(Icons.qr_code),
            ),
          if (widget.isOwner)
            IconButton(
              key: const Key('add_table'),
              tooltip: 'Thêm bàn',
              onPressed: _edit,
              icon: const Icon(Icons.add),
            ),
        ],
      ),
      body: tables == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Text(_error!),
            )
          : Column(
              children: [
                if (_error != null) Text(_error!),
                if (_requests.isNotEmpty)
                  // Nhiều yêu cầu thì cuộn trong khung, không đẩy mất sơ đồ bàn.
                  Flexible(
                    child: SingleChildScrollView(
                      child: TableRequests(
                        api: widget.api,
                        requests: _requests,
                        onChanged: _load,
                      ),
                    ),
                  ),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.all(8),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 180,
                          mainAxisExtent: 128,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                        ),
                    itemCount: shown.length,
                    itemBuilder: (_, i) => _tile(shown[i]),
                  ),
                ),
                if (widget.isOwner)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: Text('Giữ lâu vào bàn để đổi tên hoặc ẩn.'),
                  ),
              ],
            ),
    );
  }
}
