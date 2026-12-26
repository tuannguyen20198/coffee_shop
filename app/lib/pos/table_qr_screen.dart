// Mã QR gọi món của từng bàn: đường dẫn trang in và đổi mã.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'load_view.dart';

class TableQrScreen extends StatelessWidget {
  const TableQrScreen({super.key, required this.api});
  final ApiClient api;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Mã QR các bàn')),
    body: LoadView(
      api: api,
      path: '/pos/admin/table-qr',
      builder: (data, reload) => ListView(
        children: [
          ListTile(
            title: const Text('Trang in (mở bằng trình duyệt trong 15 phút)'),
            subtitle: SelectableText('${data['print_url']}'),
            trailing: IconButton(
              key: const Key('copy_print_url'),
              tooltip: 'Chép đường dẫn',
              icon: const Icon(Icons.copy),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                await Clipboard.setData(
                  ClipboardData(text: '${data['print_url']}'),
                );
                messenger.showSnackBar(
                  const SnackBar(content: Text('Đã chép.')),
                );
              },
            ),
          ),
          for (final t in data['tables'])
            ListTile(
              title: Text('${t['name']}'),
              subtitle: Text('${t['link']}'),
              trailing: TextButton(
                key: Key('reset_qr_${t['id']}'),
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: Text('Đổi mã ${t['name']}?'),
                      content: const Text('Mã đã in của bàn này sẽ hết dùng.'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Quay lại'),
                        ),
                        FilledButton(
                          key: const Key('confirm_reset_qr'),
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Đổi mã'),
                        ),
                      ],
                    ),
                  );
                  if (ok != true) return;
                  try {
                    await api.post('/pos/admin/tables/${t['id']}/qr-reset');
                    await reload();
                  } on ApiException catch (e) {
                    messenger.showSnackBar(SnackBar(content: Text(e.message)));
                  }
                },
                child: const Text('Đổi mã'),
              ),
            ),
        ],
      ),
    ),
  );
}
