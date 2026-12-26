// Tách hóa đơn: chọn món và số lượng khách này trả. Tiền do server tính ở bước sau.
import 'package:material_ui/material_ui.dart';

class SplitDialog extends StatefulWidget {
  const SplitDialog({super.key, required this.items});
  final List<dynamic> items; // các dòng của đơn bàn, server trả về

  @override
  State<SplitDialog> createState() => _SplitDialogState();
}

class _SplitDialogState extends State<SplitDialog> {
  final _picked = <int, int>{}; // mã dòng → số lượng trả

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Khách này trả món nào?'),
      content: SizedBox(
        width: 360,
        child: ListView(
          shrinkWrap: true,
          children: [for (final i in widget.items) _row(theme, i)],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Quay lại'),
        ),
        FilledButton(
          key: const Key('split_next'),
          onPressed: _picked.isEmpty
              ? null
              : () => Navigator.pop(context, [
                  for (final e in _picked.entries)
                    {'id': e.key, 'quantity': e.value},
                ]),
          child: const Text('Thu phần này'),
        ),
      ],
    );
  }

  Widget _row(ThemeData theme, Map<String, dynamic> item) {
    final id = int.parse('${item['id']}');
    final max = item['quantity'] as int;
    final n = _picked[id] ?? 0;
    void set(int value) => setState(() {
      value == 0 ? _picked.remove(id) : _picked[id] = value;
    });
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text('${item['product_name']}'),
      subtitle: Text(
        [
          'đã gọi $max',
          for (final t in item['toppings']) '+ ${t['name']} ×${t['quantity']}',
          ?item['note'],
        ].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: Key('split_minus_$id'),
            tooltip: 'Bớt',
            onPressed: n == 0 ? null : () => set(n - 1),
            icon: const Icon(Icons.remove_circle_outline),
          ),
          Text('$n', style: theme.textTheme.titleLarge),
          IconButton(
            key: Key('split_plus_$id'),
            tooltip: 'Thêm',
            onPressed: n == max ? null : () => set(n + 1),
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
    );
  }
}
