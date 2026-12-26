// Sổ nợ: ai còn nợ bao nhiêu, xem các lần ghi và trả, thu nợ.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';
import 'pos_models.dart';

class DebtsScreen extends StatefulWidget {
  const DebtsScreen({super.key, required this.api});
  final ApiClient api;

  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen> {
  List<dynamic>? _debts;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await widget.api.get('/pos/debts') as List<dynamic>;
      if (mounted) {
        setState(() {
          _debts = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final debts = _debts;
    final total = debts?.fold<int>(0, (s, d) => s + (d['balance'] as int));
    return Scaffold(
      appBar: AppBar(title: const Text('Sổ nợ')),
      body: debts == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Text(_error!),
            )
          : debts.isEmpty
          ? const Center(child: Text('Không ai đang nợ'))
          : ListView(
              children: [
                ListTile(
                  title: Text(
                    'Tổng khách còn nợ: ${formatPrice(total!)}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                for (final d in debts)
                  ListTile(
                    key: Key('debt_${d['phone']}'),
                    title: Text('${d['name']}'),
                    subtitle: Text('${d['phone']}'),
                    trailing: Text(
                      formatPrice(d['balance']),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => DebtDetailScreen(
                            api: widget.api,
                            phone: '${d['phone']}',
                          ),
                        ),
                      );
                      if (mounted) await _load();
                    },
                  ),
              ],
            ),
    );
  }
}

class DebtDetailScreen extends StatefulWidget {
  const DebtDetailScreen({super.key, required this.api, required this.phone});
  final ApiClient api;
  final String phone;

  @override
  State<DebtDetailScreen> createState() => _DebtDetailScreenState();
}

class _DebtDetailScreenState extends State<DebtDetailScreen> {
  Map<String, dynamic>? _debtor;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await widget.api.get('/pos/debts/${widget.phone}');
      if (mounted) {
        setState(() {
          _debtor = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _collect(int balance) async {
    final paid = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _CollectDialog(
        api: widget.api,
        phone: widget.phone,
        balance: balance,
      ),
    );
    if (paid != null && mounted) setState(() => _debtor = paid);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = _debtor;
    return Scaffold(
      appBar: AppBar(title: Text(d?['name'] ?? 'Sổ nợ')),
      body: d == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Text(_error!),
            )
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text(
                  'Còn nợ ${formatPrice(d['balance'])}',
                  style: theme.textTheme.headlineSmall,
                ),
                Text('${d['phone']}'),
                const SizedBox(height: 8),
                if (d['balance'] > 0)
                  FilledButton(
                    key: const Key('debt_collect'),
                    onPressed: () => _collect(d['balance']),
                    child: const Text('Thu nợ'),
                  ),
                const Divider(height: 24),
                for (final e in d['entries'])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${e['label']}'),
                    subtitle: Text('${e['time']}'),
                    trailing: Text(
                      e['amount'] < 0
                          ? '− ${formatPrice(-e['amount'])}'
                          : '+ ${formatPrice(e['amount'])}',
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Khách trả một phần hoặc hết; đóng lại kèm sổ mới.
class _CollectDialog extends StatefulWidget {
  const _CollectDialog({
    required this.api,
    required this.phone,
    required this.balance,
  });
  final ApiClient api;
  final String phone;
  final int balance;

  @override
  State<_CollectDialog> createState() => _CollectDialogState();
}

class _CollectDialogState extends State<_CollectDialog> {
  late final _amount = TextEditingController(text: '${widget.balance}');
  final _requestId = PosCart().requestId; // bấm lại không thu hai lần
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _submit(String method) async {
    if (_busy) return;
    final amount = int.tryParse(_amount.text.replaceAll(RegExp(r'[\s.]'), ''));
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Nhập số tiền khách trả.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await widget.api.post('/pos/debts/${widget.phone}/pay', {
        'request_id': _requestId,
        'amount': amount,
        'method': method,
      });
      if (mounted) Navigator.pop(context, data as Map<String, dynamic>);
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
    title: const Text('Thu nợ'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const Key('collect_amount'),
          controller: _amount,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Khách trả (đồng)'),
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
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Quay lại'),
      ),
      FilledButton.tonal(
        key: const Key('collect_transfer'),
        onPressed: _busy ? null : () => _submit('vietqr'),
        child: const Text('Chuyển khoản'),
      ),
      FilledButton(
        key: const Key('collect_cash'),
        onPressed: _busy ? null : () => _submit('cash'),
        child: const Text('Tiền mặt'),
      ),
    ],
  );
}
