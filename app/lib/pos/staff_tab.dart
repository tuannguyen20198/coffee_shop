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
          subtitle: Text(p['role'] == 'owner' ? 'Chủ quán' : 'Nhân viên'),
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
