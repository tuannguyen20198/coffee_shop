// Chốt ca: mở ca với tiền đầu ca, cuối ca đếm tiền trong ngăn kéo và so với số phải có.
// Mọi con số (kể cả chênh lệch) do server tính.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';

/// Số tiền người dùng gõ: chấp nhận dấu chấm ngăn cách nghìn.
int? _money(String text) => int.tryParse(text.trim().replaceAll('.', ''));

String _time(String iso) =>
    '${iso.substring(8, 10)}/${iso.substring(5, 7)} ${iso.substring(11, 16)}';

String _difference(int d) => d == 0
    ? 'Khớp tiền'
    : d > 0
    ? 'Dư ${formatPrice(d)}'
    : 'Hụt ${formatPrice(-d)}';

class ShiftScreen extends StatefulWidget {
  const ShiftScreen({super.key, required this.api, required this.isOwner});
  final ApiClient api;
  final bool isOwner;

  @override
  State<ShiftScreen> createState() => _ShiftScreenState();
}

class _ShiftScreenState extends State<ShiftScreen> {
  final _opening = TextEditingController();
  final _counted = TextEditingController();
  final _transfer = TextEditingController();
  final _paidOut = TextEditingController();
  final _note = TextEditingController();
  Map<String, dynamic>? _shift;
  Map<String, dynamic>? _closed; // ca vừa chốt
  List<dynamic> _history = [];
  bool _loaded = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _opening.dispose();
    _counted.dispose();
    _transfer.dispose();
    _paidOut.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final shift = await widget.api.get('/pos/shift');
      final history = widget.isOwner
          ? await widget.api.get('/pos/admin/shifts')
          : [];
      if (mounted) {
        setState(() {
          _shift = shift;
          _history = history;
          _loaded = true;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _open() async {
    final cash = _money(_opening.text);
    if (cash == null) {
      setState(() => _error = 'Nhập tiền đầu ca (số đồng).');
      return;
    }
    await _run(() async {
      await widget.api.post('/pos/shift/open', {'opening_cash': cash});
      _closed = null;
      _opening.clear();
    });
  }

  Future<void> _close() async {
    final counted = _money(_counted.text);
    final paidOut = _paidOut.text.trim().isEmpty ? 0 : _money(_paidOut.text);
    // Không bắt buộc: người chốt ca có thể không xem được tài khoản ngân hàng.
    final transferText = _transfer.text.trim();
    final transfer = transferText.isEmpty ? null : _money(transferText);
    if (counted == null ||
        paidOut == null ||
        (transferText.isNotEmpty && transfer == null)) {
      setState(() => _error = 'Nhập số tiền đếm được (số đồng).');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Chốt ca?'),
        content: Text(
          'Đếm được ${formatPrice(counted)}. Chốt rồi không sửa được.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Đếm lại'),
          ),
          FilledButton(
            key: const Key('shift_close_confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Chốt ca'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(() async {
      _closed = await widget.api.post('/pos/shift/close', {
        'counted_cash': counted,
        'paid_out': paidOut,
        'note': _note.text.trim(),
        'counted_transfer': ?transfer,
      });
      _counted.clear();
      _transfer.clear();
      _paidOut.clear();
      _note.clear();
    });
  }

  /// Chủ quán nhập (hoặc sửa) số tiền chuyển khoản sau khi xem app ngân hàng.
  Future<void> _enterTransfer(Map<String, dynamic> s) async {
    var typed = '${s['counted_transfer'] ?? ''}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tiền chuyển khoản của ca'),
        content: TextFormField(
          key: const Key('transfer_amount'),
          initialValue: typed,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Tiền vào tài khoản (đọc trong app ngân hàng)',
          ),
          onChanged: (v) => typed = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Đóng'),
          ),
          FilledButton(
            key: const Key('transfer_save'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final amount = _money(typed);
    if (amount == null) {
      setState(() => _error = 'Nhập số tiền (số đồng).');
      return;
    }
    await _run(() async {
      final saved = await widget.api.send(
        'PUT',
        '/pos/admin/shifts/${s['id']}/transfer',
        body: {'counted_transfer': amount},
      );
      if (_closed?['id'] == saved['id']) _closed = saved;
    });
  }

  /// Chuyển khoản và ghi nợ. Ca chốt trước khi có đối soát thì không có số.
  List<Widget> _others(Map<String, dynamic> s) {
    if (s['transfer_sales'] == null) return const [];
    final difference = s['transfer_difference'] as int?;
    return [
      const SizedBox(height: 8),
      Text(
        'Chuyển khoản phải vào ${formatPrice(s['expected_transfer'])}'
        ' (bán ${formatPrice(s['transfer_sales'])}, thu nợ ${formatPrice(s['debt_repaid_transfer'])})\n'
        'Bán ghi nợ ${formatPrice(s['debt_sales'])} · thu nợ tiền mặt ${formatPrice(s['debt_repaid_cash'])} (đã tính trong tiền mặt)',
      ),
      if (difference != null)
        Text(
          'Ngân hàng ${formatPrice(s['counted_transfer'])} · ${_difference(difference)}',
          style: TextStyle(
            color: difference == 0 ? null : Theme.of(context).colorScheme.error,
          ),
        )
      else if (s['closed_at'] != null)
        const Text('Chưa đối chiếu chuyển khoản'),
      if (widget.isOwner && s['closed_at'] != null)
        TextButton(
          key: Key('transfer_${s['id']}'),
          onPressed: _busy ? null : () => _enterTransfer(s),
          child: Text(
            difference == null
                ? 'Nhập tiền chuyển khoản'
                : 'Sửa số chuyển khoản',
          ),
        ),
    ];
  }

  Widget _field(TextEditingController c, String key, String label) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextField(
      key: Key(key),
      controller: c,
      keyboardType: key == 'shift_note'
          ? TextInputType.text
          : TextInputType.number,
      decoration: InputDecoration(labelText: label),
    ),
  );

  Widget _summary(Map<String, dynamic> s) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_time(s['opened_at'])} → ${_time(s['closed_at'])} · ${s['closed_by_email'] ?? ''}',
          ),
          Text(
            _difference(s['difference']),
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: s['difference'] == 0
                  ? null
                  : Theme.of(context).colorScheme.error,
            ),
          ),
          Text(
            'Đầu ca ${formatPrice(s['opening_cash'])} · bán tiền mặt ${formatPrice(s['cash_sales'])}\n'
            'Hoàn đơn cũ ${formatPrice(s['refunds'])} · lấy ra ${formatPrice(s['paid_out'])}\n'
            'Phải có ${formatPrice(s['expected_cash'])} · đếm được ${formatPrice(s['counted_cash'])}'
            '${(s['supplier_cash'] ?? 0) == 0 ? '' : '\nTrả nhà cung cấp từ ngăn kéo ${formatPrice(s['supplier_cash'])}'}'
            '${s['note'] == null ? '' : '\n${s['note']}'}',
          ),
          ..._others(s),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shift = _shift;
    return Scaffold(
      appBar: AppBar(title: const Text('Chốt ca')),
      body: !_loaded
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Text(_error!),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_closed != null) _summary(_closed!),
                if (shift == null) ...[
                  Text('Chưa mở ca', style: theme.textTheme.titleLarge),
                  _field(_opening, 'shift_opening', 'Tiền lẻ đầu ca (đồng)'),
                  const SizedBox(height: 12),
                  FilledButton(
                    key: const Key('shift_open'),
                    onPressed: _busy ? null : _open,
                    child: const Text('Mở ca'),
                  ),
                ] else ...[
                  Text(
                    'Ca mở lúc ${_time(shift['opened_at'])}',
                    style: theme.textTheme.titleLarge,
                  ),
                  Text('Tiền đầu ca ${formatPrice(shift['opening_cash'])}'),
                  // Server chỉ gửi số này cho chủ quán: nhân viên đếm mà không biết trước.
                  if (shift['expected_cash'] != null)
                    Text(
                      'Đang phải có ${formatPrice(shift['expected_cash'])}',
                      key: const Key('shift_expected'),
                    ),
                  if (shift['expected_cash'] != null) ..._others(shift),
                  _field(
                    _counted,
                    'shift_counted',
                    'Đếm được trong ngăn kéo (đồng)',
                  ),
                  _field(
                    _paidOut,
                    'shift_paid_out',
                    'Lấy ra chi việc khác (trả hàng đã ghi ở Nhập hàng thì không tính)',
                  ),
                  _field(
                    _transfer,
                    'shift_transfer',
                    'Tiền chuyển khoản trong app ngân hàng (bỏ trống nếu chưa xem)',
                  ),
                  _field(_note, 'shift_note', 'Ghi chú'),
                  const SizedBox(height: 12),
                  FilledButton(
                    key: const Key('shift_close'),
                    onPressed: _busy ? null : _close,
                    child: const Text('Chốt ca'),
                  ),
                ],
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                if (_history.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text('Các ca đã chốt', style: theme.textTheme.titleMedium),
                  for (final s in _history) _summary(s),
                ],
              ],
            ),
    );
  }
}
