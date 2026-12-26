// Đơn đã đặt trên máy này, và ô tra đơn bằng mã đơn + số điện thoại.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'order_store.dart';
import 'track_screen.dart';

class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key, required this.api, required this.store});
  final ApiClient api;
  final OrderStore store;

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  final _code = TextEditingController();
  final _phone = TextEditingController();
  List<SavedOrder> _saved = [];

  @override
  void initState() {
    super.initState();
    widget.store.read().then((orders) {
      if (mounted) setState(() => _saved = orders);
    });
  }

  @override
  void dispose() {
    _code.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _open(String code, String phone) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => TrackScreen(api: widget.api, code: code, phone: phone),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Đơn của tôi')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final o in _saved)
          ListTile(
            title: Text(o.code),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(o.code, o.phone),
          ),
        const Divider(),
        const Text('Tra đơn khác'),
        TextField(
          key: const Key('find_code'),
          controller: _code,
          decoration: const InputDecoration(labelText: 'Mã đơn (TTB-…)'),
        ),
        TextField(
          key: const Key('find_phone'),
          controller: _phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Số điện thoại đã đặt'),
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('find_order'),
          onPressed: () {
            final code = _code.text.trim().toUpperCase();
            final phone = _phone.text.trim();
            if (code.isNotEmpty && phone.isNotEmpty) _open(code, phone);
          },
          child: const Text('Tra đơn'),
        ),
      ],
    ),
  );
}
