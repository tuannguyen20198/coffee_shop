// Người đã đăng nhập nhưng chưa thuộc quán nào: mở quán của mình.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../auth_controller.dart';
import 'platform_screen.dart';

const _fields = {
  'shop_name': 'Tên quán',
  'owner_name': 'Tên chủ quán',
  'phone': 'Số điện thoại',
  'address': 'Địa chỉ quán',
};

class RegisterShopScreen extends StatefulWidget {
  const RegisterShopScreen({super.key, required this.auth});
  final AuthController auth;

  @override
  State<RegisterShopScreen> createState() => _RegisterShopScreenState();
}

class _RegisterShopScreenState extends State<RegisterShopScreen> {
  final _inputs = {for (final k in _fields.keys) k: TextEditingController()};
  String? _error;
  Map<String, String> _fieldErrors = const {};
  bool _busy = false;
  bool _superAdmin = false; // quản lý nền tảng có thể không có quán riêng

  @override
  void initState() {
    super.initState();
    _checkAdmin();
  }

  Future<void> _checkAdmin() async {
    try {
      final me = await widget.auth.api.get('/me');
      if (mounted && me is Map && me['super_admin'] == true) {
        setState(() => _superAdmin = true);
      }
    } on ApiException {
      // Không hỏi được thì vẫn đăng ký quán như thường.
    }
  }

  @override
  void dispose() {
    for (final c in _inputs.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = const {};
    });
    try {
      await widget.auth.api.post('/shops', {
        for (final e in _inputs.entries) e.key: e.value.text.trim(),
      });
      await widget.auth.reloadUser(); // thành chủ quán → vào màn bán hàng
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _fieldErrors = e.fieldErrors;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Mở quán của bạn')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                '${widget.auth.user?.email} chưa thuộc quán nào. Nếu bạn là '
                'nhân viên, nhờ chủ quán thêm email này.',
              ),
              if (_superAdmin)
                OutlinedButton.icon(
                  key: const Key('open_platform'),
                  icon: const Icon(Icons.admin_panel_settings),
                  label: const Text('Quản trị nền tảng'),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => PlatformScreen(api: widget.auth.api),
                    ),
                  ),
                ),
              for (final e in _fields.entries)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: TextField(
                    key: Key('register_${e.key}'),
                    controller: _inputs[e.key],
                    keyboardType: e.key == 'phone' ? TextInputType.phone : null,
                    decoration: InputDecoration(
                      labelText: e.value,
                      errorText: _fieldErrors[e.key],
                    ),
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('register_submit'),
                onPressed: _busy ? null : _submit,
                child: const Text('Tạo quán'),
              ),
              TextButton(
                key: const Key('register_logout'),
                onPressed: widget.auth.logout,
                child: const Text('Đăng xuất'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
