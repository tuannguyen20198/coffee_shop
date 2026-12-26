// Trạng thái một đơn online. Tự tải lại mỗi 15 giây.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';

String orderStatusText(Map<String, dynamic> o) {
  final delivery = o['delivery_address'] != null;
  return switch (o['status']) {
    'cancelled' => 'Đơn đã hủy: ${o['cancel_reason']}',
    'paid' => '${delivery ? 'Đã giao' : 'Đã lấy'} món. Cảm ơn bạn!',
    _ => switch (o['progress']) {
      'preparing' => 'Quán đang làm',
      'ready' =>
        delivery ? 'Món đã xong, chờ giao' : 'Món đã xong, mời bạn đến lấy',
      'delivering' => 'Đang giao đến bạn',
      _ => 'Đã gửi đơn, chờ quán nhận',
    },
  };
}

class TrackScreen extends StatefulWidget {
  const TrackScreen({
    super.key,
    required this.api,
    required this.code,
    required this.phone,
    this.justPlaced = false,
  });
  final ApiClient api;
  final String code;
  final String phone;
  final bool justPlaced;

  @override
  State<TrackScreen> createState() => _TrackScreenState();
}

class _TrackScreenState extends State<TrackScreen> {
  Map<String, dynamic>? _order;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await widget.api.post('/shop/orders/lookup', {
        'order_code': widget.code,
        'phone': widget.phone,
      });
      if (mounted) {
        setState(() {
          _order = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final o = _order;
    return Scaffold(
      appBar: AppBar(title: Text('Đơn ${widget.code}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.justPlaced)
            Text(
              'Đặt hàng thành công. Mã đơn của bạn: ${widget.code}',
              key: const Key('shop_success'),
              style: theme.textTheme.titleLarge,
            ),
          if (_error != null) Text(_error!),
          if (o == null && _error == null)
            const Center(child: CircularProgressIndicator()),
          if (o != null) ...[
            const SizedBox(height: 12),
            Text(
              orderStatusText(o),
              key: const Key('shop_order_status'),
              style: theme.textTheme.headlineSmall,
            ),
            Text(
              '${o['delivery_address'] == null ? 'Giờ lấy' : 'Giờ nhận'}: '
              '${'${o['pickup_at']}'.substring(11, 16)}',
            ),
            if (o['delivery_address'] != null) ...[
              Text(
                'Giao đến: ${o['delivery_address']}'
                '${o['delivery_zone'] == null ? '' : ' (${o['delivery_zone']})'}',
              ),
              Text('Phí giao: ${formatPrice(o['delivery_fee'])}'),
            ],
            const Divider(),
            for (final i in o['items'])
              Text(
                [
                  '${i['quantity']} × ${i['product_name']}',
                  for (final t in i['toppings'])
                    '+ ${t['name']} ×${t['quantity']}',
                  ?i['note'],
                ].join(', '),
              ),
            const SizedBox(height: 8),
            Text(
              'Tổng tiền: ${formatPrice(o['total'])}',
              style: theme.textTheme.titleLarge,
            ),
          ],
        ],
      ),
    );
  }
}
