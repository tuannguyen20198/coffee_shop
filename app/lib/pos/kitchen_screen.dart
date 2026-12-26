// Màn hình bếp: món cần làm của bàn, mang về và online, cũ trước. Tự tải lại mỗi 5 giây.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';

class KitchenScreen extends StatefulWidget {
  const KitchenScreen({super.key, required this.api});
  final ApiClient api;

  @override
  State<KitchenScreen> createState() => _KitchenScreenState();
}

class _KitchenScreenState extends State<KitchenScreen> {
  List<dynamic>? _tickets;
  String? _error;
  Timer? _timer;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await widget.api.get('/pos/kitchen') as List<dynamic>;
      if (mounted) {
        setState(() {
          _tickets = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _done(Map<String, dynamic> ticket) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.api.post('/pos/kitchen/${ticket['order_code']}/done', {
        'item_ids': [for (final i in ticket['items']) i['id']],
      });
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  String _title(Map<String, dynamic> t) => switch (t['source']) {
    'table' => '${t['table_name']}',
    'online' => 'Online · ${t['customer_name']}',
    _ => 'Mang về · ${'${t['order_code']}'.split('-').last}',
  };

  Widget _card(Map<String, dynamic> t) {
    final theme = Theme.of(context);
    final time = '${t['due_at']}'.substring(11, 16);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${_title(t)} · ${t['source'] == 'online' ? 'lấy lúc ' : ''}$time',
              style: theme.textTheme.titleLarge,
            ),
            for (final i in t['items']) ...[
              const SizedBox(height: 6),
              Text(
                '${i['quantity']} × ${i['product_name']}',
                style: theme.textTheme.headlineSmall,
              ),
              for (final x in i['toppings'])
                Text(
                  '+ ${x['name']} ×${x['quantity']}',
                  style: theme.textTheme.titleMedium,
                ),
              if (i['note'] != null)
                Text(
                  '${i['note']}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
            ],
            if (t['note'] != null) Text('Ghi chú đơn: ${t['note']}'),
            const SizedBox(height: 8),
            FilledButton(
              key: Key('done_${t['order_code']}'),
              onPressed: _busy ? null : () => _done(t),
              child: const Text('Xong'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tickets = _tickets;
    return Scaffold(
      appBar: AppBar(
        title: Text('Bếp${tickets == null ? '' : ' (${tickets.length})'}'),
      ),
      body: tickets == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Text(_error!),
            )
          : ListView(
              padding: const EdgeInsets.all(8),
              children: [
                if (_error != null) Text(_error!),
                if (tickets.isEmpty)
                  const Center(child: Text('Hết món, nghỉ tay nhé')),
                for (final t in tickets) _card(t),
              ],
            ),
    );
  }
}
