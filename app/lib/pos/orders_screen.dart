// Đơn tại quầy theo ngày. Chủ quán hủy được đơn, bắt buộc ghi lý do.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';
import 'date_stepper.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key, required this.api, required this.canCancel});
  final ApiClient api;
  final bool canCancel;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  List<dynamic>? _orders;
  String? _error;
  DateTime? _anchor; // null = hôm nay

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final anchor = _anchor;
    final query = anchor == null ? '' : '?date=${isoDay(anchor)}';
    try {
      final data = await widget.api.get('/pos/orders$query') as List<dynamic>;
      // Đổi ngày trong lúc chờ: bỏ câu trả lời cũ.
      if (mounted && anchor == _anchor) {
        setState(() {
          _orders = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _cancel(String code, {required bool transfer}) async {
    var reason = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Hủy đơn $code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (transfer)
              const Text(
                'Đơn này khách đã chuyển khoản: nhớ trả lại tiền cho khách.',
              ),
            TextField(
              key: const Key('cancel_reason'),
              autofocus: true,
              maxLength: 200,
              decoration: const InputDecoration(labelText: 'Lý do hủy'),
              onChanged: (v) => reason = v,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Không hủy'),
          ),
          FilledButton(
            key: const Key('cancel_confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hủy đơn'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (reason.trim().isEmpty) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Cần ghi lý do hủy.')),
        );
        return;
      }
      await widget.api.post('/pos/orders/$code/cancel', {'reason': reason});
      await _load();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  void _show(DateTime? anchor) {
    setState(() {
      _anchor = anchor;
      _orders = null;
      _error = null;
    });
    _load();
  }

  String _describe(Map<String, dynamic> item) {
    final extras = [
      for (final t in item['toppings']) '${t['name']} ×${t['quantity']}',
      if (item['note'] != null) item['note'],
    ].join(', ');
    final line = '${item['quantity']} × ${item['product_name']}';
    return extras.isEmpty ? line : '$line ($extras)';
  }

  @override
  Widget build(BuildContext context) {
    final orders = _orders;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Đơn hàng'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          DateStepper(anchor: _anchor, onChanged: _show),
          Expanded(child: _list(orders)),
        ],
      ),
    );
  }

  Widget _list(List<dynamic>? orders) {
    return _error != null
        ? Center(child: Text(_error!))
        : orders == null
        ? const Center(child: CircularProgressIndicator())
        : orders.isEmpty
        ? const Center(child: Text('Ngày này chưa có đơn'))
        : ListView(
            children: [
              for (final o in orders)
                ListTile(
                  title: Text(
                    '${o['order_code']} · ${formatPrice(o['total'])}',
                  ),
                  subtitle: Text(
                    [
                      // Giờ Việt Nam lấy thẳng từ chuỗi server trả (+07:00).
                      '${'${o['created_at']}'.substring(11, 16)} · '
                          '${o['status'] == 'cancelled'
                              ? 'ĐÃ HỦY: ${o['cancel_reason']}'
                              : o['status'] == 'pending'
                              ? '${o['table_name'] ?? 'Đơn online'}, chưa thu tiền'
                              : o['payment_method'] == 'vietqr'
                              ? 'Đã nhận chuyển khoản'
                              : 'Đã thu tiền mặt'}',
                      for (final i in o['items']) _describe(i),
                    ].join('\n'),
                  ),
                  trailing: widget.canCancel && o['status'] != 'cancelled'
                      ? TextButton(
                          key: Key('cancel_${o['order_code']}'),
                          onPressed: () => _cancel(
                            o['order_code'],
                            transfer: o['payment_method'] == 'vietqr',
                          ),
                          child: const Text('Hủy'),
                        )
                      : null,
                ),
            ],
          );
  }
}
