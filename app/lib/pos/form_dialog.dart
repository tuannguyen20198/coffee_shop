// Hộp thoại nhập vài ô chữ rồi gửi server; lỗi của server hiện ngay trong hộp.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';

/// Số người dùng gõ: chấp nhận dấu phẩy thập phân (0,2).
num? parseAmount(String text) => num.tryParse(text.trim().replaceAll(',', '.'));

/// [fields]: khóa → (nhãn, giá trị sẵn). Trả true nếu đã lưu.
Future<bool> showFormDialog(
  BuildContext context, {
  required String title,
  required Map<String, (String, String)> fields,
  required Future<void> Function(Map<String, String>) onSave,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _FormDialog(title, fields, onSave),
    ) ??
    false;

class _FormDialog extends StatefulWidget {
  const _FormDialog(this.title, this.fields, this.onSave);
  final String title;
  final Map<String, (String, String)> fields;
  final Future<void> Function(Map<String, String>) onSave;

  @override
  State<_FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<_FormDialog> {
  late final _controllers = {
    for (final e in widget.fields.entries)
      e.key: TextEditingController(text: e.value.$2),
  };
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await widget.onSave({
        for (final e in _controllers.entries) e.key: e.value.text.trim(),
      });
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
    title: Text(widget.title),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final e in widget.fields.entries)
            TextField(
              key: Key('form_${e.key}'),
              controller: _controllers[e.key],
              decoration: InputDecoration(labelText: e.value.$1),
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
        onPressed: _busy ? null : () => Navigator.pop(context, false),
        child: const Text('Đóng'),
      ),
      FilledButton(
        key: const Key('form_save'),
        onPressed: _busy ? null : _save,
        child: const Text('Lưu'),
      ),
    ],
  );
}
