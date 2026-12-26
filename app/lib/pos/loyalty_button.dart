// Khách tích điểm: nhập số điện thoại, xem điểm, chọn đổi điểm. Server tính điểm và tiền giảm.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';

typedef LoyaltyChoice = ({String? phone, bool redeem});

class LoyaltyButton extends StatelessWidget {
  const LoyaltyButton({
    super.key,
    required this.api,
    required this.value,
    required this.onChanged,
  });
  final ApiClient api;
  final LoyaltyChoice value;

  /// null: đang bận, không cho đổi.
  final ValueChanged<LoyaltyChoice>? onChanged;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    key: const Key('loyalty'),
    onPressed: onChanged == null
        ? null
        : () async {
            final choice = await showDialog<LoyaltyChoice>(
              context: context,
              builder: (_) => _LoyaltyDialog(api: api, value: value),
            );
            if (choice != null) onChanged!(choice);
          },
    icon: const Icon(Icons.card_giftcard),
    label: Text(
      value.phone == null
          ? 'Khách tích điểm'
          : '${value.phone}${value.redeem ? ' · đổi điểm' : ''}',
    ),
  );
}

class _LoyaltyDialog extends StatefulWidget {
  const _LoyaltyDialog({required this.api, required this.value});
  final ApiClient api;
  final LoyaltyChoice value;

  @override
  State<_LoyaltyDialog> createState() => _LoyaltyDialogState();
}

class _LoyaltyDialogState extends State<_LoyaltyDialog> {
  late final _phone = TextEditingController(text: widget.value.phone ?? '');
  Map<String, dynamic>? _found; // {phone, points, needed}
  late bool _redeem = widget.value.redeem;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.value.phone != null) _check();
  }

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await widget.api.post('/pos/loyalty', {
        'phone': _phone.text.trim(),
      });
      if (mounted) setState(() => _found = data);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    final enough = found != null && found['points'] >= found['needed'];
    return AlertDialog(
      title: const Text('Khách tích điểm'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('loyalty_phone'),
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Số điện thoại'),
              // Sửa số thì số điểm vừa xem không còn đúng.
              onChanged: (_) => setState(() {
                _found = null;
                _redeem = false;
              }),
              onSubmitted: (_) => _check(),
            ),
            if (found == null)
              TextButton(
                key: const Key('loyalty_check'),
                onPressed: _busy ? null : _check,
                child: const Text('Xem điểm'),
              )
            else ...[
              const SizedBox(height: 8),
              Text(
                'Đang có ${found['points']} điểm (đủ ${found['needed']} được tặng một phần)',
                key: const Key('loyalty_points'),
              ),
              if (enough)
                SwitchListTile(
                  key: const Key('loyalty_redeem'),
                  contentPadding: EdgeInsets.zero,
                  title: Text('Đổi ${found['needed']} điểm cho đơn này'),
                  value: _redeem,
                  onChanged: (v) => setState(() => _redeem = v),
                ),
            ],
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (_busy) const LinearProgressIndicator(),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('loyalty_clear'),
          onPressed: () => Navigator.pop(context, (phone: null, redeem: false)),
          child: const Text('Bỏ số'),
        ),
        FilledButton(
          key: const Key('loyalty_done'),
          // Chỉ nhận số server đã kiểm.
          onPressed: found == null
              ? null
              : () => Navigator.pop(context, (
                  phone: '${found['phone']}',
                  redeem: enough && _redeem,
                )),
          child: const Text('Xong'),
        ),
      ],
    );
  }
}
