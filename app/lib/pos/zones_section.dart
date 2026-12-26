// Khu vực giao và phí từng khu, nằm trong màn Cài đặt.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';

class ZonesSection extends StatefulWidget {
  const ZonesSection({super.key, required this.api});
  final ApiClient api;

  @override
  State<ZonesSection> createState() => _ZonesSectionState();
}

class _ZonesSectionState extends State<ZonesSection> {
  List<dynamic> _zones = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await widget.api.get('/pos/admin/zones');
      if (mounted && data is List) {
        setState(() {
          _zones = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _edit([Map<String, dynamic>? zone]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ZoneDialog(api: widget.api, zone: zone),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _show(Map<String, dynamic> zone, bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.api.send(
        'PATCH',
        '/pos/admin/zones/${zone['id']}',
        body: {'is_hidden': !on},
      );
      await _load();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 12),
      const Text(
        'Phí theo khu vực (có khu đang bật thì khách phải chọn khu, không dùng '
        'phí mỗi đơn ở trên). Khu lưu ngay, không cần bấm Lưu.',
      ),
      if (_error != null) Text(_error!),
      for (final z in _zones)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${z['name']}'),
          subtitle: Text(formatPrice(z['fee'])),
          onTap: () => _edit(z),
          trailing: Switch(
            value: z['is_hidden'] != true,
            onChanged: (on) => _show(z, on),
          ),
        ),
      OutlinedButton(
        key: const Key('add_zone'),
        onPressed: _edit,
        child: const Text('Thêm khu'),
      ),
    ],
  );
}

class _ZoneDialog extends StatefulWidget {
  const _ZoneDialog({required this.api, this.zone});
  final ApiClient api;
  final Map<String, dynamic>? zone; // null = thêm mới

  @override
  State<_ZoneDialog> createState() => _ZoneDialogState();
}

class _ZoneDialogState extends State<_ZoneDialog> {
  late final _name = TextEditingController(text: widget.zone?['name'] ?? '');
  late final _fee = TextEditingController(text: '${widget.zone?['fee'] ?? ''}');
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _fee.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final fee = int.tryParse(_fee.text.replaceAll(RegExp(r'[\s.]'), ''));
    if (_name.text.trim().isEmpty || fee == null) {
      setState(() => _error = 'Cần tên khu và phí (số đồng).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final zone = widget.zone;
    try {
      await widget.api.send(
        zone == null ? 'POST' : 'PATCH',
        zone == null ? '/pos/admin/zones' : '/pos/admin/zones/${zone['id']}',
        body: {'name': _name.text.trim(), 'fee': fee},
      );
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.zone == null ? 'Thêm khu' : 'Sửa khu'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const Key('zone_name'),
          controller: _name,
          decoration: const InputDecoration(labelText: 'Tên khu'),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('zone_fee'),
          controller: _fee,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Phí giao (đồng)'),
        ),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context, false),
        child: const Text('Đóng'),
      ),
      FilledButton(
        key: const Key('zone_save'),
        onPressed: _busy ? null : _save,
        child: const Text('Lưu'),
      ),
    ],
  );
}
