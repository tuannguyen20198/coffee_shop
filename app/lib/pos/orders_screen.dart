// Đơn theo ngày, hoặc tìm theo mã đơn / số điện thoại / tên khách ở mọi ngày.
// Chủ quán hủy được đơn, bắt buộc ghi lý do.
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
  final _search = TextEditingController();
  String _query = ''; // rỗng = xem theo ngày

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

  void _find(String text) {
    final query = text.trim();
    if (query.isNotEmpty && query.length < 3) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Gõ ít nhất 3 ký tự.')));
      return;
    }
    setState(() {
      _query = query;
      _orders = null;
      _error = null;
    });
    _load();
  }

  Future<void> _load() async {
    final anchor = _anchor;
    final search = _query;
    final path = search.isNotEmpty
        ? '/pos/orders/search?q=${Uri.encodeQueryComponent(search)}'
        : anchor == null
        ? '/pos/orders'
        : '/pos/orders?date=${isoDay(anchor)}';
    try {
      final data = await widget.api.get(path) as List<dynamic>;
      // Đổi ngày hoặc từ khóa trong lúc chờ: bỏ câu trả lời cũ.
      if (mounted && anchor == _anchor && search == _query) {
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
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: TextField(
              key: const Key('order_search'),
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: _find,
              decoration: InputDecoration(
                labelText: 'Tìm mã đơn, số điện thoại, tên khách',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        key: const Key('order_search_clear'),
                        tooltip: 'Bỏ tìm',
                        onPressed: () {
                          _search.clear();
                          _find('');
                        },
                        icon: const Icon(Icons.close),
                      ),
              ),
            ),
          ),
          if (_query.isEmpty) DateStepper(anchor: _anchor, onChanged: _show),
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
        ? Center(
            child: Text(
              _query.isEmpty ? 'Ngày này chưa có đơn' : 'Không thấy đơn nào',
            ),
          )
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
                      // Đang tìm thì đơn thuộc nhiều ngày: ghi thêm ngày.
                      '${_query.isEmpty ? '' : '${'${o['created_at']}'.substring(8, 10)}/${'${o['created_at']}'.substring(5, 7)} '}'
                          '${'${o['created_at']}'.substring(11, 16)} · '
                          '${o['status'] == 'cancelled'
                              ? 'ĐÃ HỦY: ${o['cancel_reason']}'
                              : o['status'] == 'pending'
                              ? '${o['table_name'] ?? 'Đơn online'}, chưa thu tiền'
                              : o['payment_method'] == 'debt'
                              ? 'Ghi nợ'
                              : o['payment_method'] == 'vietqr'
                              ? 'Đã nhận chuyển khoản'
                              : 'Đã thu tiền mặt'}',
                      if (o['customer_phone'] != null)
                        '${o['customer_name']} · ${o['customer_phone']}',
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
