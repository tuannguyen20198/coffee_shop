// Chấm công: ai cũng tự vào ca, ra ca; chủ quán xem tổng giờ từng người theo
// ngày, tuần, tháng và sửa giờ sai (quên ra ca…).
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'date_stepper.dart';

/// 510 → "8 giờ 30 phút".
String workedText(int minutes) =>
    '${minutes ~/ 60} giờ${minutes % 60 == 0 ? '' : ' ${minutes % 60} phút'}';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key, required this.api, required this.isOwner});
  final ApiClient api;
  final bool isOwner;

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  Map<String, dynamic>? _mine;
  List<dynamic> _people = const [];
  String _period = 'week';
  DateTime? _anchor;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final anchor = _anchor;
    final period = _period;
    try {
      final mine = await widget.api.get('/pos/attendance');
      final people = widget.isOwner
          ? await widget.api.get(
              '/pos/admin/attendance?period=$period'
              '${anchor == null ? '' : '&date=${isoDay(anchor)}'}',
            )
          : const [];
      // Đổi kỳ trong lúc chờ: bỏ câu trả lời cũ.
      if (mounted && anchor == _anchor && period == _period) {
        setState(() {
          _mine = mine;
          _people = people;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _clock(bool into) async {
    if (!into) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Ra ca?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Chưa'),
            ),
            FilledButton(
              key: const Key('clock_out_confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Ra ca'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    if (!mounted || _busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.api.post('/pos/attendance/${into ? 'in' : 'out'}', {});
      await _load();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _fix(Map<String, dynamic> entry, String email) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _FixDialog(api: widget.api, entry: entry, email: email),
    );
    if (saved == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mine = _mine;
    final open = mine?['open'];
    return Scaffold(
      appBar: AppBar(title: const Text('Chấm công')),
      body: mine == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Text(_error!),
            )
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                if (_error != null) Text(_error!),
                Text(
                  open == null
                      ? 'Bạn chưa vào ca'
                      : 'Đang trong ca từ ${open['time_in']}',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                FilledButton(
                  key: const Key('clock_button'),
                  onPressed: _busy ? null : () => _clock(open == null),
                  child: Text(open == null ? 'Vào ca' : 'Ra ca'),
                ),
                for (final e in mine['today'])
                  Text('Hôm nay: ${e['time_in']} – ${e['time_out'] ?? '…'}'),
                if (widget.isOwner) ..._report(theme),
              ],
            ),
    );
  }

  List<Widget> _report(ThemeData theme) => [
    const Divider(height: 32),
    Text('Giờ công của quán', style: theme.textTheme.titleMedium),
    Wrap(
      spacing: 8,
      children: [
        for (final p in const ['day', 'week', 'month'])
          ChoiceChip(
            key: Key('period_$p'),
            label: Text(periodNames[p]!),
            selected: _period == p,
            onSelected: (_) {
              setState(() {
                _period = p;
                _anchor = null;
              });
              _load();
            },
          ),
      ],
    ),
    DateStepper(
      anchor: _anchor,
      period: _period,
      onChanged: (d) {
        setState(() => _anchor = d);
        _load();
      },
    ),
    if (_people.isEmpty) const Center(child: Text('Chưa ai chấm công')),
    for (final p in _people)
      ExpansionTile(
        key: Key('person_${p['email']}'),
        title: Text('${p['email']}'),
        subtitle: Text(workedText(p['minutes'])),
        children: [
          for (final e in p['entries'])
            ListTile(
              title: Text(
                '${e['day']} · ${e['time_in']} – ${e['time_out'] ?? 'chưa ra ca'}',
              ),
              subtitle: e['time_out'] == null
                  ? null
                  : Text(workedText(e['minutes'])),
              trailing: IconButton(
                key: Key('fix_${e['id']}'),
                tooltip: 'Sửa giờ',
                onPressed: () => _fix(e, '${p['email']}'),
                icon: const Icon(Icons.edit),
              ),
            ),
        ],
      ),
  ];
}

class _FixDialog extends StatefulWidget {
  const _FixDialog({
    required this.api,
    required this.entry,
    required this.email,
  });
  final ApiClient api;
  final Map<String, dynamic> entry;
  final String email;

  @override
  State<_FixDialog> createState() => _FixDialogState();
}

class _FixDialogState extends State<_FixDialog> {
  late final _in = TextEditingController(text: widget.entry['time_in']);
  late final _out = TextEditingController(text: widget.entry['time_out'] ?? '');
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _in.dispose();
    _out.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.send(
        'PATCH',
        '/pos/admin/attendance/${widget.entry['id']}',
        body: {'time_in': _in.text.trim(), 'time_out': _out.text.trim()},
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
    title: Text('Sửa giờ ngày ${widget.entry['day']}'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.email),
        TextField(
          key: const Key('fix_in'),
          controller: _in,
          decoration: const InputDecoration(labelText: 'Vào ca (HH:MM)'),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('fix_out'),
          controller: _out,
          decoration: const InputDecoration(labelText: 'Ra ca (HH:MM)'),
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
        key: const Key('fix_save'),
        onPressed: _busy ? null : _save,
        child: const Text('Lưu'),
      ),
    ],
  );
}
