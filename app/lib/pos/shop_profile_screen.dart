// Hồ sơ quán: đường dẫn đặt món gửi khách, tên, địa chỉ, logo, màu.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'form_dialog.dart';

const _fields = {
  'name': 'Tên quán',
  'address': 'Địa chỉ',
  'phone': 'Điện thoại',
  'logo_url': 'Địa chỉ ảnh logo (https://…)',
  'color': 'Màu (#RRGGBB)',
};

class ShopProfileScreen extends StatefulWidget {
  const ShopProfileScreen({super.key, required this.api});
  final ApiClient api;

  @override
  State<ShopProfileScreen> createState() => _ShopProfileScreenState();
}

class _ShopProfileScreenState extends State<ShopProfileScreen> {
  Map<String, dynamic>? _shop;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final Map<String, dynamic> data = await widget.api.get('/pos/admin/shop');
      if (mounted) setState(() => _shop = data);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _edit() async {
    final shop = _shop!;
    await showFormDialog(
      context,
      title: 'Sửa hồ sơ quán',
      fields: {
        for (final e in _fields.entries)
          e.key: (e.value, '${shop[e.key] ?? ''}'),
      },
      onSave: (values) async {
        await widget.api.send('PUT', '/pos/admin/shop', body: values);
      },
    );
    if (mounted) await _load();
  }

  /// Trang đặt món nằm cùng máy chủ với API.
  String get _link =>
      '${widget.api.baseUrl.replaceFirst(RegExp(r'/api/v1$'), '')}'
      '/shop/${_shop!['slug']}';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Hồ sơ quán'),
      actions: [
        if (_shop != null)
          IconButton(
            key: const Key('edit_shop'),
            tooltip: 'Sửa',
            onPressed: _edit,
            icon: const Icon(Icons.edit),
          ),
      ],
    ),
    body: _shop == null
        ? Center(
            child: _error == null
                ? const CircularProgressIndicator()
                : TextButton(onPressed: _load, child: Text('$_error Thử lại')),
          )
        : ListView(
            children: [
              ListTile(
                title: const Text('Trang đặt món gửi khách'),
                subtitle: SelectableText(_link),
                trailing: IconButton(
                  key: const Key('copy_shop_link'),
                  tooltip: 'Chép đường dẫn',
                  icon: const Icon(Icons.copy),
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    await Clipboard.setData(ClipboardData(text: _link));
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Đã chép.')),
                    );
                  },
                ),
              ),
              Center(
                child: Image.network(
                  '$_link/qr.png',
                  key: const Key('shop_qr'),
                  width: 240,
                  height: 240,
                  errorBuilder: (_, _, _) => const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Chưa tải được mã QR.'),
                  ),
                ),
              ),
              ListTile(
                title: const Text('Trang in mã QR (mở bằng trình duyệt)'),
                subtitle: SelectableText('$_link/qr'),
              ),
              for (final e in _fields.entries)
                ListTile(
                  title: Text(e.value),
                  subtitle: Text('${_shop![e.key] ?? 'Chưa có'}'),
                ),
            ],
          ),
  );
}
