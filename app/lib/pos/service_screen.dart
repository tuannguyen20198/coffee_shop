// Phía quán: thông báo từ nền tảng, gói đang dùng, gửi yêu cầu hỗ trợ.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';
import 'form_dialog.dart';
import 'load_view.dart';

String planPrice(Object? price) => switch (price) {
  null => 'Chưa công bố giá',
  0 => 'Miễn phí',
  final int p => '${formatPrice(p)}/tháng',
  _ => '',
};

class ServiceScreen extends StatelessWidget {
  const ServiceScreen({super.key, required this.api});
  final ApiClient api;

  Widget _title(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Gói và hỗ trợ')),
    body: ListView(
      children: [
        LoadView(
          api: api,
          path: '/announcements',
          builder: (data, _) => Column(
            children: [
              for (final a in data)
                ListTile(
                  leading: const Icon(Icons.campaign),
                  title: Text('${a['message']}'),
                ),
            ],
          ),
        ),
        _title(context, 'Gói đang dùng'),
        LoadView(
          api: api,
          path: '/pos/admin/subscription',
          builder: (data, _) => Column(
            children: [
              ListTile(
                title: Text('${data['plan']}'.toUpperCase()),
                subtitle: Text(
                  data['paid_until'] == null
                      ? 'Không thời hạn'
                      : '${data['expired'] == true ? 'Đã hết hạn' : 'Dùng tới'}'
                            ' ${data['paid_until']}',
                ),
              ),
              for (final p in data['plans'])
                ListTile(
                  dense: true,
                  title: Text('${p['name']} · ${planPrice(p['price'])}'),
                  subtitle: p['description'] == null
                      ? null
                      : Text('${p['description']}'),
                ),
              const ListTile(
                dense: true,
                title: Text('Muốn đổi gói hay gia hạn: gửi yêu cầu bên dưới.'),
              ),
            ],
          ),
        ),
        _title(context, 'Yêu cầu hỗ trợ'),
        LoadView(
          api: api,
          path: '/support',
          builder: (data, reload) => Column(
            children: [
              OutlinedButton.icon(
                key: const Key('new_support'),
                icon: const Icon(Icons.support_agent),
                label: const Text('Gửi yêu cầu'),
                onPressed: () async {
                  final sent = await showFormDialog(
                    context,
                    title: 'Cần hỗ trợ gì?',
                    fields: {'message': ('Nội dung', '')},
                    onSave: (v) async {
                      await api.post('/support', v);
                    },
                  );
                  if (sent) await reload();
                },
              ),
              for (final r in data)
                ListTile(
                  title: Text('${r['message']}'),
                  subtitle: Text(
                    r['reply'] == null
                        ? 'Đang chờ trả lời'
                        : 'Trả lời: ${r['reply']}',
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}
