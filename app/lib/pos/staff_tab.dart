// Tài khoản nhân viên (chủ quán): cấp quyền theo email, thu quyền.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';

class StaffTab extends StatefulWidget {
  const StaffTab({super.key, required this.api});
  final ApiClient api;

  @override
  State<StaffTab> createState() => _StaffTabState();
}

class _StaffTabState extends State<StaffTab> {
  final _email = TextEditingController();
  List<dynamic> _people = [];
  Map<String, String> _labels = {}; // mã quyền → tên tiếng Việt
  String? _error;

  @override
  void initState() {
    super.initState();
    _run(() async {});
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() job) async {
    String? error;
    try {
      await job();
    } on ApiException catch (e) {
      error = e.fieldErrors['email'] ?? e.message;
    }
    try {
      if (_labels.isEmpty) {
        final list = await widget.api.get('/pos/admin/permissions') as List;
        _labels = {for (final p in list) '${p['key']}': '${p['label']}'};
      }
      final data = await widget.api.get('/pos/admin/staff');
      if (mounted) {
        setState(() {
          _people = data;
          _error = error;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _editRights(Map<String, dynamic> person) async {
    final chosen = <String>{for (final p in person['permissions'] ?? []) '$p'};
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text('Quyền của ${person['email']}'),
          content: SizedBox(
            width: 420,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final e in _labels.entries)
                  CheckboxListTile(
                    key: Key('perm_${e.key}'),
                    title: Text(e.value),
                    value: chosen.contains(e.key),
                    onChanged: (on) => setDialog(
                      () =>
                          on == true ? chosen.add(e.key) : chosen.remove(e.key),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Đóng'),
            ),
            FilledButton(
              key: const Key('perm_save'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await _run(
      () => widget.api.send(
        'PUT',
        '/pos/admin/staff/${person['id']}/permissions',
        body: {'permissions': chosen.toList()},
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(12),
    children: [
      TextField(
        key: const Key('staff_email'),
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        decoration: InputDecoration(
          labelText: 'Email nhân viên mới',
          errorText: _error,
        ),
      ),
      const SizedBox(height: 8),
      FilledButton(
        key: const Key('add_staff'),
        onPressed: () => _run(() async {
          await widget.api.post('/pos/admin/staff', {
            'email': _email.text.trim(),
          });
          _email.clear();
        }),
        child: const Text('Cấp quyền nhân viên'),
      ),
      for (final p in _people)
        ListTile(
          title: Text(p['email']),
          key: Key('staff_${p['id']}'),
          subtitle: Text(
            p['role'] == 'owner'
                ? 'Chủ quán · đủ quyền'
                : [for (final k in p['permissions'] ?? []) _labels['$k'] ?? k]
                      .join(', '),
          ),
          onTap: p['role'] == 'owner' ? null : () => _editRights(p),
          trailing: p['role'] == 'owner'
              ? null
              : TextButton(
                  onPressed: () => _run(
                    () => widget.api.delete('/pos/admin/staff/${p['id']}'),
                  ),
                  child: const Text('Thu quyền'),
                ),
        ),
    ],
  );
}
