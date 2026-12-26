// Khách hàng (chủ quán): ai mua gì, còn nợ, điểm. Số liệu do server tính.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';
import 'form_dialog.dart';

const _sorts = {'recent': 'Mới mua', 'spent': 'Mua nhiều', 'debt': 'Còn nợ'};

/// "26/12 09:30" từ giờ ISO server trả (đã là giờ Việt Nam).
String _when(Object? iso) {
  final s = '$iso';
  return '${s.substring(8, 10)}/${s.substring(5, 7)} ${s.substring(11, 16)}';
}

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key, required this.api});
  final ApiClient api;

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _search = TextEditingController();
  String _sort = 'recent';
  List<dynamic>? _customers;
  String? _error;
  int _asked = 0; // chỉ nhận câu trả lời của lần hỏi mới nhất

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final mine = ++_asked;
    final query = Uri(
      queryParameters: {'q': _search.text.trim(), 'sort': _sort},
    ).query;
    try {
      final data = await widget.api.get('/pos/admin/customers?$query');
      if (mounted && mine == _asked) {
        setState(() {
          _customers = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted && mine == _asked) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final customers = _customers;
    return Scaffold(
      appBar: AppBar(title: const Text('Khách hàng')),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              key: const Key('customer_search'),
              controller: _search,
              decoration: const InputDecoration(
                labelText: 'Tìm theo tên hoặc số điện thoại',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (_) => _load(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 8,
              children: [
                for (final s in _sorts.entries)
                  ChoiceChip(
                    key: Key('sort_${s.key}'),
                    label: Text(s.value),
                    selected: _sort == s.key,
                    onSelected: (_) {
                      setState(() => _sort = s.key);
                      _load();
                    },
                  ),
              ],
            ),
          ),
          if (_error != null)
            Center(child: Text(_error!))
          else if (customers == null)
            const Center(child: CircularProgressIndicator())
          else if (customers.isEmpty)
            const Center(child: Text('Chưa có khách nào ghi số điện thoại'))
          else
            for (final c in customers)
              ListTile(
                key: Key('customer_${c['phone']}'),
                title: Text(
                  c['name'] == null ? '${c['phone']}' : '${c['name']}',
                ),
                subtitle: Text(
                  [
                    if (c['name'] != null) '${c['phone']}',
                    '${c['orders']} đơn · mua gần nhất ${_when(c['last_at'])}',
                    [
                      if (c['debt'] != 0) 'Nợ ${formatPrice(c['debt'])}',
                      if (c['points'] != 0) '${c['points']} điểm',
                    ].join(' · '),
                    if (c['note'] != null) '📝 ${c['note']}',
                  ].where((line) => line.isNotEmpty).join('\n'),
                ),
                trailing: Text(
                  formatPrice(c['spent']),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          _CustomerOrders(api: widget.api, customer: c),
                    ),
                  );
                  if (mounted) await _load(); // tên, ghi chú có thể vừa đổi
                },
              ),
        ],
      ),
    );
  }
}

/// Các đơn gần nhất của một số (server trả tối đa 50, kể cả đơn đã hủy).
class _CustomerOrders extends StatefulWidget {
  const _CustomerOrders({required this.api, required this.customer});
  final ApiClient api;
  final Map<String, dynamic> customer;

  @override
  State<_CustomerOrders> createState() => _CustomerOrdersState();
}

class _CustomerOrdersState extends State<_CustomerOrders> {
  late final Future<dynamic> _orders = widget.api.get(
    '/pos/orders/search?q=${widget.customer['phone']}',
  );

  Future<void> _edit() async {
    final c = widget.customer;
    final saved = await showFormDialog(
      context,
      title: 'Khách ${c['phone']}',
      fields: {
        'name': ('Tên (trống: lấy theo đơn)', '${c['name'] ?? ''}'),
        'note': ('Ghi chú', '${c['note'] ?? ''}'),
      },
      onSave: (v) async {
        await widget.api.send(
          'PUT',
          '/pos/admin/customers/${c['phone']}',
          body: v,
        );
        c['name'] = v['name']!.isEmpty ? c['name'] : v['name'];
        c['note'] = v['note']!.isEmpty ? null : v['note'];
      },
    );
    if (saved && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.customer;
    return Scaffold(
      appBar: AppBar(
        title: Text('${c['name'] ?? c['phone']}'),
        actions: [
          IconButton(
            key: const Key('edit_customer'),
            tooltip: 'Sửa tên, ghi chú',
            onPressed: _edit,
            icon: const Icon(Icons.edit),
          ),
        ],
      ),
      body: FutureBuilder<dynamic>(
        future: _orders,
        builder: (context, snapshot) {
          final error = snapshot.error;
          if (error != null) {
            return Center(
              child: Text(error is ApiException ? error.message : '$error'),
            );
          }
          final orders = snapshot.data as List<dynamic>?;
          if (orders == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            children: [
              for (final o in orders)
                ListTile(
                  title: Text(
                    '${_when(o['created_at'])} · ${o['order_code']}'
                    '${o['status'] == 'cancelled'
                        ? ' · đã hủy'
                        : o['status'] == 'pending'
                        ? ' · chưa thu'
                        : ''}',
                  ),
                  subtitle: Text(
                    [
                      for (final i in o['items'])
                        '${i['quantity']} × ${i['product_name']}',
                    ].join(', '),
                  ),
                  trailing: Text(formatPrice(o['total'])),
                ),
            ],
          );
        },
      ),
    );
  }
}
