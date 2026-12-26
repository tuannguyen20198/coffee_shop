// Ghi nợ cho ai: tên và số điện thoại, hoặc chạm một khách đã có trong sổ.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';

/// Trả về {customer_name, phone} để gửi server, hoặc null nếu bỏ.
class DebtorDialog extends StatefulWidget {
  const DebtorDialog({super.key, required this.api, required this.total});
  final ApiClient api;
  final int total;

  @override
  State<DebtorDialog> createState() => _DebtorDialogState();
}

class _DebtorDialogState extends State<DebtorDialog> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  List<dynamic> _known = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await widget.api.get('/pos/debts');
      if (mounted && data is List) setState(() => _known = data);
    } on ApiException {
      // Không tải được danh sách thì vẫn gõ tay được.
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _done() {
    final name = _name.text.trim();
    final phone = _phone.text.replaceAll(RegExp(r'[\s.]'), '');
    if (name.isEmpty || !RegExp(r'^0\d{9}$').hasMatch(phone)) {
      setState(() => _error = 'Cần tên và số điện thoại 10 số.');
      return;
    }
    Navigator.pop(context, {'customer_name': name, 'phone': phone});
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Ghi nợ ${formatPrice(widget.total)}'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_known.isNotEmpty)
            Wrap(
              spacing: 8,
              children: [
                for (final d in _known.take(8))
                  ActionChip(
                    key: Key('debtor_${d['phone']}'),
                    label: Text('${d['name']}'),
                    onPressed: () => setState(() {
                      _name.text = '${d['name']}';
                      _phone.text = '${d['phone']}';
                    }),
                  ),
              ],
            ),
          TextField(
            key: const Key('debtor_name'),
            controller: _name,
            decoration: const InputDecoration(labelText: 'Tên khách'),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('debtor_phone'),
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Số điện thoại'),
          ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Quay lại'),
      ),
      FilledButton(
        key: const Key('debtor_save'),
        onPressed: _done,
        child: const Text('Ghi nợ'),
      ),
    ],
  );
}
