// Món khách tự gọi ở bàn đang chờ: nhận thì vào đơn bàn và xuống bếp.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';

class TableRequests extends StatelessWidget {
  const TableRequests({
    super.key,
    required this.api,
    required this.requests,
    required this.onChanged,
  });
  final ApiClient api;
  final List<dynamic> requests;
  final Future<void> Function() onChanged;

  Future<void> _answer(BuildContext context, Object? id, String action) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await api.post('/pos/table-requests/$id/$action');
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
    await onChanged();
  }

  static String _line(dynamic i) => [
    '${i['quantity']} × ${i['name']}',
    if ((i['toppings'] as List).isNotEmpty) '+ ${i['toppings'].join(', ')}',
    if (i['note'] != null) '(${i['note']})',
  ].join(' ');

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final r in requests)
        Card(
          child: ListTile(
            title: Text(
              '${r['table_name']} gọi món · ${formatPrice(r['total'])}',
            ),
            subtitle: Text([for (final i in r['summary']) _line(i)].join('\n')),
            trailing: Wrap(
              children: [
                IconButton(
                  key: Key('reject_${r['id']}'),
                  tooltip: 'Từ chối',
                  icon: const Icon(Icons.close),
                  onPressed: () => _answer(context, r['id'], 'reject'),
                ),
                IconButton.filled(
                  key: Key('accept_${r['id']}'),
                  tooltip: 'Nhận',
                  icon: const Icon(Icons.check),
                  onPressed: () => _answer(context, r['id'], 'accept'),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}
