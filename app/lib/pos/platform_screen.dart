// Quản trị nền tảng (Super Admin): quán, tài khoản, gói, hỗ trợ, thông báo.
// Chỉ có thông tin quán và tiền gói, không có đơn hàng hay doanh thu của quán.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';
import 'form_dialog.dart';
import 'load_view.dart';
import 'service_screen.dart';

class PlatformScreen extends StatelessWidget {
  const PlatformScreen({super.key, required this.api});
  final ApiClient api;

  /// Gửi một việc ghi, lỗi thì báo dưới màn hình, xong thì tải lại.
  Future<void> _send(
    BuildContext context,
    Future<void> Function() reload,
    String method,
    String path,
    Object body,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await api.send(method, path, body: body);
      await reload();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Widget _list(
    String path,
    List<Widget> Function(dynamic data, Future<void> Function() reload) rows,
  ) => LoadView(
    api: api,
    path: path,
    builder: (data, reload) => ListView(children: rows(data, reload)),
  );

  Widget _overview() => _list('/admin/overview', (d, _) {
    Widget row(String label, Object? value) =>
        ListTile(title: Text(label), trailing: Text('$value'));
    return [
      row('Số quán', d['shops']),
      row('Quán đang khóa', d['locked_shops']),
      row('Quán trả phí còn hạn', d['paid_shops']),
      row('Quán hết hạn gói', d['expired_shops']),
      row('Tài khoản', d['users']),
      row('Yêu cầu hỗ trợ chờ trả lời', d['open_support']),
      row('Thu tiền gói tháng này', formatPrice(d['revenue_month'])),
      row('Thu tiền gói tổng cộng', formatPrice(d['revenue_total'])),
    ];
  });

  Widget _shops(BuildContext context) => _list('/admin/shops', (data, reload) {
    Future<void> renew(Map<String, dynamic> shop, String plan) async {
      final path = '/admin/shops/${shop['id']}/subscription';
      if (plan == 'free') {
        return _send(context, reload, 'POST', path, {'plan': plan});
      }
      final saved = await showFormDialog(
        context,
        title: 'Gia hạn ${plan.toUpperCase()} · ${shop['name']}',
        fields: {
          'months': ('Số tháng', '1'),
          'amount': ('Số tiền đã thu (đồng)', ''),
          'note': ('Ghi chú', ''),
        },
        onSave: (v) async {
          await api.post(path, {
            'plan': plan,
            'months': int.tryParse(v['months']!),
            'amount': int.tryParse(v['amount']!.replaceAll('.', '')),
            'note': v['note'],
          });
        },
      );
      if (saved) await reload();
    }

    return [
      for (final s in data)
        ListTile(
          key: Key('shop_${s['id']}'),
          title: Text(
            '${s['name']}${s['status'] == 'locked' ? ' · ĐANG KHÓA' : ''}',
          ),
          subtitle: Text(
            '/shop/${s['slug']} · ${'${s['plan']}'.toUpperCase()}'
            '${s['paid_until'] == null ? '' : ' tới ${s['paid_until']}'}\n'
            '${s['owner_name'] ?? ''} ${s['phone'] ?? ''} '
            '${s['owner_email'] ?? ''}',
          ),
          trailing: PopupMenuButton<String>(
            key: Key('shop_menu_${s['id']}'),
            onSelected: (v) => switch (v) {
              'locked' || 'active' => _send(
                context,
                reload,
                'PATCH',
                '/admin/shops/${s['id']}',
                {'status': v},
              ),
              _ => renew(s, v),
            },
            itemBuilder: (_) => [
              if (s['status'] == 'locked')
                const PopupMenuItem(value: 'active', child: Text('Mở quán'))
              else
                const PopupMenuItem(value: 'locked', child: Text('Khóa quán')),
              const PopupMenuItem(value: 'pro', child: Text('Gia hạn PRO')),
              const PopupMenuItem(
                value: 'business',
                child: Text('Gia hạn BUSINESS'),
              ),
              const PopupMenuItem(value: 'free', child: Text('Về gói FREE')),
            ],
          ),
        ),
    ];
  });

  Widget _users(BuildContext context) => _list('/admin/users', (data, reload) {
    return [
      for (final u in data)
        SwitchListTile(
          key: Key('user_${u['id']}'),
          title: Text('${u['email']}'),
          subtitle: Text(
            u['is_super_admin'] == true
                ? 'Super Admin'
                : '${u['shops'] ?? 'Chưa thuộc quán nào'}',
          ),
          // Bật = đang dùng được.
          value: u['blocked'] != true,
          onChanged: u['is_super_admin'] == true
              ? null
              : (on) => _send(
                  context,
                  reload,
                  'PATCH',
                  '/admin/users/${u['id']}',
                  {'blocked': !on},
                ),
        ),
    ];
  });

  Widget _plans(BuildContext context) => _list('/admin/plans', (data, reload) {
    return [
      for (final p in data)
        ListTile(
          key: Key('plan_${p['code']}'),
          title: Text('${p['name']} · ${planPrice(p['price'])}'),
          subtitle: Text('${p['description'] ?? ''}'),
          trailing: const Icon(Icons.edit),
          onTap: () async {
            final saved = await showFormDialog(
              context,
              title: 'Gói ${p['code']}'.toUpperCase(),
              fields: {
                'name': ('Tên gói', '${p['name']}'),
                'price': (
                  'Giá mỗi tháng (trống: chưa đặt)',
                  '${p['price'] ?? ''}',
                ),
                'description': ('Mô tả', '${p['description'] ?? ''}'),
              },
              onSave: (v) async {
                final price = v['price']!.replaceAll('.', '');
                await api.send(
                  'PUT',
                  '/admin/plans/${p['code']}',
                  body: {
                    'name': v['name'],
                    // Gõ sai thì gửi nguyên chữ để server báo, không âm thầm xóa giá.
                    'price': price.isEmpty
                        ? null
                        : int.tryParse(price) ?? price,
                    'description': v['description'],
                  },
                );
              },
            );
            if (saved) await reload();
          },
        ),
    ];
  });

  Widget _support(BuildContext context) =>
      _list('/admin/support', (data, reload) {
        return [
          for (final r in data)
            ListTile(
              key: Key('ticket_${r['id']}'),
              title: Text('${r['shop_name']}: ${r['message']}'),
              subtitle: Text(
                '${r['email']}'
                '${r['reply'] == null ? '' : '\nTrả lời: ${r['reply']}'}',
              ),
              trailing: Text(r['status'] == 'open' ? 'Chờ' : 'Xong'),
              onTap: () async {
                final saved = await showFormDialog(
                  context,
                  title: 'Trả lời ${r['shop_name']}',
                  fields: {'reply': ('Trả lời', '${r['reply'] ?? ''}')},
                  onSave: (v) async {
                    await api.send(
                      'PATCH',
                      '/admin/support/${r['id']}',
                      body: {'reply': v['reply'], 'status': 'closed'},
                    );
                  },
                );
                if (saved) await reload();
              },
            ),
        ];
      });

  Widget _announcements(BuildContext context) =>
      _list('/admin/announcements', (data, reload) {
        return [
          Padding(
            padding: const EdgeInsets.all(8),
            child: OutlinedButton.icon(
              key: const Key('new_announcement'),
              icon: const Icon(Icons.campaign),
              label: const Text('Đăng thông báo'),
              onPressed: () async {
                final saved = await showFormDialog(
                  context,
                  title: 'Thông báo cho mọi quán',
                  fields: {'message': ('Nội dung', '')},
                  onSave: (v) async {
                    await api.post('/admin/announcements', v);
                  },
                );
                if (saved) await reload();
              },
            ),
          ),
          for (final a in data)
            SwitchListTile(
              title: Text('${a['message']}'),
              value: a['is_active'] == true,
              onChanged: (on) => _send(
                context,
                reload,
                'PATCH',
                '/admin/announcements/${a['id']}',
                {'is_active': on},
              ),
            ),
        ];
      });

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 6,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Quản trị nền tảng'),
        bottom: const TabBar(
          isScrollable: true,
          tabs: [
            Tab(text: 'Tổng quan'),
            Tab(text: 'Quán'),
            Tab(text: 'Tài khoản'),
            Tab(text: 'Gói'),
            Tab(text: 'Hỗ trợ'),
            Tab(text: 'Thông báo'),
          ],
        ),
      ),
      body: TabBarView(
        children: [
          _overview(),
          _shops(context),
          _users(context),
          _plans(context),
          _support(context),
          _announcements(context),
        ],
      ),
    ),
  );
}
