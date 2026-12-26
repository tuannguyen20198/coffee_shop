// Đơn online chưa thu tiền: nhận đơn, báo xong, thu tiền khi khách lấy. Tự tải lại mỗi 10 giây.

import '../api_client.dart';
import '../models.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'pos_live.dart';

class OnlineOrdersScreen extends StatefulWidget {
  const OnlineOrdersScreen({super.key, required this.api});
  final ApiClient api;

  @override
  State<OnlineOrdersScreen> createState() => _OnlineOrdersScreenState();
}

class _OnlineOrdersScreenState extends State<OnlineOrdersScreen> {
  List<dynamic>? _orders;
  String? _error;
  Timer? _timer;
  bool _busy = false;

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
      final data = await widget.api.get('/pos/online-orders') as List<dynamic>;
      if (mounted) {
        setState(() {
          _orders = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _post(String code, String action, Object body) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.api.post('/pos/online-orders/$code/$action', body);
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _collect(Map<String, dynamic> o, String method) async {
    final how = method == 'cash' ? 'tiền mặt' : 'chuyển khoản';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Đã nhận ${formatPrice(o['total'])} $how?'),
        content: Text('Đơn ${o['order_code']} · ${o['customer_name']}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Chưa'),
          ),
          FilledButton(
            key: const Key('collect_confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Đã nhận'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await _post(o['order_code'], 'collect', {'payment_method': method});
    }
  }

  Future<void> _reject(String code) async {
    var reason = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Từ chối đơn $code'),
        content: TextField(
          key: const Key('reject_reason'),
          autofocus: true,
          maxLength: 200,
          decoration: const InputDecoration(labelText: 'Lý do (khách sẽ thấy)'),
          onChanged: (v) => reason = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            key: const Key('reject_confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Từ chối đơn'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (reason.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Cần ghi lý do.')));
      return;
    }
    await _post(code, 'cancel', {'reason': reason});
  }

  Widget _card(Map<String, dynamic> o) {
    final theme = Theme.of(context);
    final String code = o['order_code'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              // Giờ Việt Nam lấy thẳng từ chuỗi server trả (+07:00).
              '${o['delivery_address'] == null ? 'Lấy' : 'GIAO'} lúc '
              '${'${o['pickup_at']}'.substring(11, 16)} · ${formatPrice(o['total'])}',
              style: theme.textTheme.titleLarge,
            ),
            Text('${o['customer_name']} · ${o['customer_phone']} · $code'),
            if (o['delivery_address'] != null)
              // Chọn được để chép sang ứng dụng bản đồ.
              SelectableText(
                '${o['delivery_address']} '
                '${o['delivery_zone'] == null ? '' : '· ${o['delivery_zone']} '}'
                '(phí giao ${formatPrice(o['delivery_fee'])})',
                style: theme.textTheme.titleMedium,
              ),
            for (final i in o['items'])
              Text(
                [
                  '${i['quantity']} × ${i['product_name']}',
                  for (final t in i['toppings'])
                    '+ ${t['name']} ×${t['quantity']}',
                  ?i['note'],
                ].join(', '),
                style: theme.textTheme.titleMedium,
              ),
            if (o['note'] != null) Text('Ghi chú: ${o['note']}'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (o['progress'] == 'new')
                  FilledButton(
                    key: Key('prepare_$code'),
                    onPressed: () =>
                        _post(code, 'advance', {'progress': 'preparing'}),
                    child: const Text('Nhận đơn'),
                  ),
                if (o['progress'] == 'preparing')
                  FilledButton(
                    key: Key('ready_$code'),
                    onPressed: () =>
                        _post(code, 'advance', {'progress': 'ready'}),
                    child: const Text('Món đã xong'),
                  ),
                if (o['progress'] == 'ready' && o['delivery_address'] != null)
                  FilledButton(
                    key: Key('deliver_$code'),
                    onPressed: () =>
                        _post(code, 'advance', {'progress': 'delivering'}),
                    child: const Text('Đang giao'),
                  ),
                if (o['progress'] == 'delivering')
                  const Chip(label: Text('Đang giao')),
                if (o['progress'] != 'new') ...[
                  FilledButton.tonal(
                    key: Key('cash_$code'),
                    onPressed: () => _collect(o, 'cash'),
                    child: const Text('Thu tiền mặt'),
                  ),
                  FilledButton.tonal(
                    key: Key('transfer_$code'),
                    onPressed: () => _collect(o, 'vietqr'),
                    child: const Text('Thu chuyển khoản'),
                  ),
                ],
                TextButton(
                  key: Key('reject_$code'),
                  onPressed: () => _reject(code),
                  child: const Text('Từ chối'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final orders = _orders;
    return Scaffold(
      appBar: AppBar(title: const Text('Đơn online')),
      body: orders == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Text(_error!),
            )
          : ListView(
              padding: const EdgeInsets.all(8),
              children: [
                if (_error != null) Text(_error!),
                if (orders.isEmpty)
                  const Center(child: Text('Chưa có đơn online nào đang chờ')),
                for (final o in orders) _card(o),
              ],
            ),
    );
  }
}
