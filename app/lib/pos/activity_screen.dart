// Nhật ký hoạt động trong một ngày (chủ quán): ai hủy đơn, bỏ món, đổi giá,
// đổi cài đặt, lúc mấy giờ.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import 'date_stepper.dart';

const _icons = {
  'cancel': Icons.cancel,
  'remove': Icons.remove_shopping_cart,
  'price': Icons.sell,
  'menu': Icons.restaurant_menu,
  'discount': Icons.percent,
  'staff': Icons.badge,
  'settings': Icons.settings,
  'debt': Icons.menu_book,
  'stock': Icons.inventory_2,
  'shift': Icons.point_of_sale,
  'customer': Icons.people,
};

/// Nhóm lọc → các loại việc server trả về.
const _filters = {
  'all': ('Tất cả', <String>{}),
  'money': ('Hủy, bỏ món, nợ', {'cancel', 'remove', 'debt', 'shift'}),
  'price': ('Giá, giảm giá', {'price', 'discount'}),
  'other': ('Khác', {'menu', 'staff', 'settings', 'stock', 'customer'}),
};

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key, required this.api});
  final ApiClient api;

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  List<dynamic>? _entries;
  String? _error;
  String _filter = 'all';
  DateTime? _anchor; // null = hôm nay

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final anchor = _anchor;
    final query = anchor == null ? '' : '?date=${isoDay(anchor)}';
    try {
      final data =
          await widget.api.get('/pos/admin/activity$query') as List<dynamic>;
      // Đổi ngày trong lúc chờ: bỏ câu trả lời cũ.
      if (mounted && anchor == _anchor) {
        setState(() {
          _entries = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _show(DateTime? anchor) {
    setState(() {
      _anchor = anchor;
      _entries = null;
      _error = null;
    });
    _load();
  }

  void _detail(Map<String, dynamic> e, List<dynamic> changes) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${e['message']}'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final c in changes) ...[
                Text(
                  '${c['label']}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text('Trước: ${c['before']}'),
                Text('Sau: ${c['after']}'),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Nhật ký hoạt động'),
      actions: [
        IconButton(
          tooltip: 'Tải lại',
          onPressed: _load,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          DateStepper(anchor: _anchor, onChanged: _show),
          Wrap(
            spacing: 8,
            children: [
              for (final MapEntry(key: id, value: (label, _))
                  in _filters.entries)
                ChoiceChip(
                  key: Key('filter_$id'),
                  label: Text(label),
                  selected: _filter == id,
                  onSelected: (_) => setState(() => _filter = id),
                ),
            ],
          ),
          Expanded(child: _list()),
        ],
      ),
    ),
  );

  Widget _list() {
    if (_error != null) return Center(child: Text(_error!));
    final entries = _entries;
    if (entries == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final kinds = _filters[_filter]!.$2;
    final shown = [
      for (final e in entries)
        if (kinds.isEmpty || kinds.contains(e['kind'])) e,
    ];
    if (shown.isEmpty) return const Center(child: Text('Không có gì để xem'));
    return ListView.separated(
      itemCount: shown.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final e = shown[i];
        final changes = e['changes'] as List<dynamic>? ?? [];
        return ListTile(
          onTap: changes.isEmpty ? null : () => _detail(e, changes),
          trailing: changes.isEmpty ? null : const Icon(Icons.chevron_right),
          leading: Icon(_icons[e['kind']] ?? Icons.info),
          title: Text('${e['message']}'),
          subtitle: Text('${e['time']} · ${e['actor']}'),
        );
      },
    );
  }
}
