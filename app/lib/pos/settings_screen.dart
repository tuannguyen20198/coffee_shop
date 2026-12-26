// Cài đặt quán (chủ quán): giờ mở cửa, nhận đơn online, giao hàng, ảnh QR.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'zones_section.dart';

const _modes = {
  'auto': 'Theo giờ mở cửa',
  'open': 'Luôn nhận',
  'closed': 'Tạm đóng',
};

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.api});
  final ApiClient api;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _open = TextEditingController();
  final _close = TextEditingController();
  final _qr = TextEditingController();
  final _fee = TextEditingController();
  final _freeFrom = TextEditingController();
  bool _delivery = false;
  bool _loyalty = false;
  String _mode = 'auto';
  bool? _accepting; // null = chưa tải xong
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _open.dispose();
    _close.dispose();
    _qr.dispose();
    _fee.dispose();
    _freeFrom.dispose();
    super.dispose();
  }

  void _fill(Map<String, dynamic> s) {
    _open.text = s['open_time'];
    _close.text = s['close_time'];
    _qr.text = s['qr_image_url'] ?? '';
    _mode = s['online_mode'];
    _delivery = s['delivery_enabled'] ?? false;
    _loyalty = s['loyalty_enabled'] ?? false;
    _fee.text = '${s['delivery_fee'] ?? 0}';
    _freeFrom.text = '${s['free_delivery_from'] ?? ''}';
    _accepting = s['accepting_online'];
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final data = await widget.api.get('/pos/admin/settings');
      if (mounted) setState(() => _fill(data));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  /// Số tiền người dùng gõ ("15.000" cũng được). Trống là null, gõ sai là -1.
  int? _money(TextEditingController c) {
    final text = c.text.replaceAll(RegExp(r'[\s.]'), '');
    return text.isEmpty ? null : int.tryParse(text) ?? -1;
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await widget.api.send(
        'PUT',
        '/pos/admin/settings',
        body: {
          'open_time': _open.text.trim(),
          'close_time': _close.text.trim(),
          'online_mode': _mode,
          'qr_image_url': _qr.text.trim(),
          'delivery_enabled': _delivery,
          'loyalty_enabled': _loyalty,
          'delivery_fee': _money(_fee) ?? 0,
          'free_delivery_from': _money(_freeFrom),
        },
      );
      if (!mounted) return;
      setState(() => _fill(data));
      messenger.showSnackBar(const SnackBar(content: Text('Đã lưu.')));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget field(TextEditingController c, String key, String label) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TextField(
        key: Key(key),
        controller: c,
        decoration: InputDecoration(labelText: label),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: _accepting == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : TextButton(
                      onPressed: _load,
                      child: Text('$_error Thử lại'),
                    ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text('Giờ mở cửa', style: theme.textTheme.titleMedium),
                field(_open, 'settings_open', 'Mở cửa (HH:MM)'),
                field(_close, 'settings_close', 'Đóng cửa (HH:MM)'),
                const SizedBox(height: 24),
                Text('Đơn online', style: theme.textTheme.titleMedium),
                Text(_accepting! ? 'Đang nhận đơn' : 'Đang đóng'),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final m in _modes.entries)
                      ChoiceChip(
                        key: Key('mode_${m.key}'),
                        label: Text(m.value),
                        selected: _mode == m.key,
                        onSelected: (_) => setState(() => _mode = m.key),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                Text('Giao tận nơi', style: theme.textTheme.titleMedium),
                SwitchListTile(
                  key: const Key('settings_delivery'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Nhận đơn giao hàng'),
                  value: _delivery,
                  onChanged: (v) => setState(() => _delivery = v),
                ),
                if (_delivery) ...[
                  field(_fee, 'settings_fee', 'Phí giao mỗi đơn (đồng)'),
                  field(
                    _freeFrom,
                    'settings_free_from',
                    'Miễn phí cho đơn từ (để trống: không)',
                  ),
                  ZonesSection(api: widget.api),
                ],
                const SizedBox(height: 24),
                Text('Tích điểm', style: theme.textTheme.titleMedium),
                SwitchListTile(
                  key: const Key('settings_loyalty'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Đủ 10 phần cơm tặng một phần'),
                  value: _loyalty,
                  onChanged: (v) => setState(() => _loyalty = v),
                ),
                const SizedBox(height: 24),
                Text('Chuyển khoản', style: theme.textTheme.titleMedium),
                field(_qr, 'settings_qr', 'Địa chỉ ảnh QR (https://…)'),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                const SizedBox(height: 16),
                FilledButton(
                  key: const Key('settings_save'),
                  onPressed: _busy ? null : _save,
                  child: const Text('Lưu'),
                ),
              ],
            ),
    );
  }
}
