// Kho, định mức, chi phí và lợi nhuận (chủ quán). Mọi số tiền do server tính.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';
import 'date_stepper.dart';
import 'form_dialog.dart';
import 'pos_models.dart';

const _expenseNames = {
  'ingredient': 'Mua nguyên liệu',
  'electric': 'Tiền điện',
  'water': 'Tiền nước',
  'rent': 'Thuê mặt bằng',
  'salary': 'Lương nhân viên',
  'packaging': 'Bao bì',
  'other': 'Phát sinh',
};

class StockScreen extends StatefulWidget {
  const StockScreen({super.key, required this.api});
  final ApiClient api;

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  List<dynamic> _ingredients = [];
  List<dynamic> _recipes = [];
  Map<String, dynamic>? _profit;
  PosMenu? _menu;
  String _period = 'day';
  DateTime? _anchor; // null = kỳ hiện tại
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = widget.api;
    try {
      final menu = PosMenu(await api.get('/pos/menu'));
      final ingredients = await api.get('/pos/admin/ingredients');
      final recipes = await api.get('/pos/admin/recipes');
      final period = _period;
      final anchor = _anchor;
      final date = anchor == null ? '' : '&date=${isoDay(anchor)}';
      final profit = await api.get('/pos/reports/profit?period=$period$date');
      // Đổi kỳ hoặc ngày trong lúc chờ: bỏ câu trả lời cũ.
      if (mounted && period == _period && anchor == _anchor) {
        setState(() {
          _menu = menu;
          _ingredients = ingredients;
          _recipes = recipes;
          _profit = profit;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _form(
    String title,
    Map<String, (String, String)> fields,
    Future<void> Function(Map<String, String>) onSave,
  ) async {
    if (await showFormDialog(
      context,
      title: title,
      fields: fields,
      onSave: onSave,
    )) {
      await _load();
    }
  }

  void _move(Map<String, dynamic> i, String kind, String title) => _form(
    '$title ${i['name']}',
    {
      'quantity': (
        kind == 'adjust'
            ? 'Số đếm được thực tế (${i['unit']})'
            : 'Số lượng (${i['unit']})',
        '',
      ),
      if (kind == 'in')
        'price': ('Giá nhập mỗi ${i['unit']} (đồng)', '${i['unit_cost']}'),
      'note': ('Ghi chú', ''),
    },
    (v) => widget.api.post('/pos/admin/ingredients/${i['id']}/moves', {
      'kind': kind,
      'quantity': parseAmount(v['quantity']!) ?? -1,
      if (kind == 'in') 'unit_price': parseAmount(v['price']!)?.round() ?? -1,
      'note': v['note'],
    }),
  );

  Future<void> _history(Map<String, dynamic> i) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final moves = await widget.api.get(
        '/pos/admin/ingredients/${i['id']}/moves',
      ) as List<dynamic>;
      if (!mounted) return;
      const kinds = {
        'in': 'Nhập',
        'out': 'Xuất',
        'adjust': 'Điều chỉnh',
        'sale': 'Bán',
        'return': 'Hủy đơn',
      };
      await showModalBottomSheet<void>(
        context: context,
        builder: (_) => ListView(
          children: [
            ListTile(title: Text('Lịch sử ${i['name']}')),
            for (final m in moves)
              ListTile(
                title: Text(
                  '${kinds[m['kind']]} ${m['quantity']} ${i['unit']}'
                  '${m['unit_price'] == null ? '' : ' · ${formatPrice(m['unit_price'])}'}',
                ),
                subtitle: Text(
                  [m['at'], ?m['order_code'], ?m['note']].join(' · '),
                ),
              ),
          ],
        ),
      );
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  /// Sửa định mức của một món hoặc topping: mỗi nguyên liệu một ô, bỏ trống = không dùng.
  void _editRecipe(String key, int id, String name) {
    final current = {
      for (final r in _recipes)
        if ('${r[key]}' == '$id') '${r['ingredient_id']}': '${r['quantity']}',
    };
    _form(
      'Định mức: $name',
      {
        for (final i in _ingredients)
          '${i['id']}': (
            '${i['name']} (${i['unit']} mỗi phần)',
            current['${i['id']}'] ?? '',
          ),
      },
      (v) => widget.api.send(
        'PUT',
        '/pos/admin/recipes',
        body: {
          key: id,
          'items': [
            for (final e in v.entries)
              if (e.value.isNotEmpty)
                {
                  'ingredient_id': int.parse(e.key),
                  'quantity': parseAmount(e.value) ?? -1,
                },
          ],
        },
      ),
    );
  }

  Widget _stockTab() => ListView(
    children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: FilledButton(
          onPressed: () => _form(
            'Thêm nguyên liệu',
            {
              'name': ('Tên', ''),
              'unit': ('Đơn vị (kg, lít, cái…)', ''),
              'low': ('Báo sắp hết khi còn', '0'),
            },
            (v) => widget.api.post('/pos/admin/ingredients', {
              'name': v['name'],
              'unit': v['unit'],
              'low_stock': parseAmount(v['low']!) ?? -1,
            }),
          ),
          child: const Text('Thêm nguyên liệu'),
        ),
      ),
      for (final i in _ingredients)
        ListTile(
          key: Key('ingredient_${i['id']}'),
          title: Text('${i['name']}: ${i['stock']} ${i['unit']}'),
          subtitle: Text(
            '${i['is_low'] ? 'SẮP HẾT · ' : ''}Giá nhập ${formatPrice(i['unit_cost'])}'
            '${i['avg_cost'] == null ? '' : ' · bình quân ${formatPrice(i['avg_cost'])}'}',
          ),
          onTap: () => _history(i),
          trailing: Wrap(
            children: [
              TextButton(
                key: Key('stock_in_${i['id']}'),
                onPressed: () => _move(i, 'in', 'Nhập'),
                child: const Text('Nhập'),
              ),
              TextButton(
                onPressed: () => _move(i, 'out', 'Xuất'),
                child: const Text('Xuất'),
              ),
              TextButton(
                onPressed: () => _move(i, 'adjust', 'Kiểm kê'),
                child: const Text('Sửa'),
              ),
            ],
          ),
        ),
    ],
  );

  Widget _recipeTab() {
    String summary(String key, int id) {
      final parts = [
        for (final r in _recipes)
          if ('${r[key]}' == '$id')
            for (final i in _ingredients)
              if ('${i['id']}' == '${r['ingredient_id']}')
                '${i['name']} ${r['quantity']} ${i['unit']}',
      ];
      return parts.isEmpty ? 'Chưa đặt định mức' : parts.join(', ');
    }

    return ListView(
      children: [
        for (final p in _menu!.products)
          ListTile(
            title: Text(p.name),
            subtitle: Text(summary('product_id', p.id)),
            onTap: () => _editRecipe('product_id', p.id, p.name),
          ),
        for (final t in _menu!.toppings)
          ListTile(
            title: Text(t.name),
            subtitle: Text(summary('topping_id', t.id)),
            onTap: () => _editRecipe('topping_id', t.id, t.name),
          ),
      ],
    );
  }

  Widget _expenseTab() => ListView(
    padding: const EdgeInsets.all(12),
    children: [
      const Text('Chạm loại chi để ghi một khoản:'),
      const Text('Mua nguyên liệu thì ghi ở ⋮ → Nhập hàng.'),
      Wrap(
        spacing: 8,
        children: [
          for (final e in _expenseNames.entries)
            // Khoản "mua nguyên liệu" đã ghi trước đây vẫn hiện bên dưới.
            if (e.key != 'ingredient')
              ActionChip(
                key: Key('expense_${e.key}'),
                label: Text(e.value),
                onPressed: () => _form(
                  e.value,
                  {
                    'amount': ('Số tiền (đồng)', ''),
                    'date': (
                      'Ngày chi (năm-tháng-ngày)',
                      DateTime.now().toIso8601String().substring(0, 10),
                    ),
                    'note': ('Ghi chú', ''),
                  },
                  (v) => widget.api.post('/pos/admin/expenses', {
                    'category': e.key,
                    'amount':
                        int.tryParse(v['amount']!.replaceAll('.', '')) ?? -1,
                    'spent_on': v['date'],
                    'note': v['note'],
                  }),
                ),
              ),
        ],
      ),
      for (final x in _profit!['expenses'])
        ListTile(
          title: Text(
            '${_expenseNames[x['category']]}: ${formatPrice(x['amount'])}',
          ),
          subtitle: Text([x['spent_on'], ?x['note']].join(' · ')),
        ),
    ],
  );

  Widget _profitTab() {
    final p = _profit!;
    Widget row(String label, String key, {bool bold = false}) => ListTile(
      dense: true,
      title: Text(label),
      trailing: Text(
        formatPrice(p[key]),
        key: Key('profit_$key'),
        style: bold
            ? Theme.of(context).textTheme.titleLarge
            : Theme.of(context).textTheme.titleMedium,
      ),
    );
    final missing = p['missing_recipe'] as List<dynamic>;
    return ListView(
      children: [
        row('Doanh thu', 'revenue'),
        row('Giá vốn (theo định mức)', 'cogs'),
        row('Lợi nhuận gộp', 'gross_profit', bold: true),
        row('Chi phí điện, nước, thuê, lương, phát sinh', 'operating_cost'),
        if (p['waste'] != null)
          row('Hao hụt (hỏng, xuất bỏ, kiểm kê thiếu)', 'waste'),
        row('Tổng chi phí (giá vốn, chi phí, hao hụt)', 'total_cost'),
        row('Lợi nhuận sau chi phí', 'net_profit', bold: true),
        if (missing.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Chưa đặt định mức cho: ${missing.join(', ')}. '
              'Giá vốn đang thiếu nên lợi nhuận cao hơn thực tế.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        const Divider(),
        row('Giá trị hàng đã mua trong kỳ', 'purchases'),
        row('Doanh thu trừ chi phí và hàng đã mua', 'cash_result'),
        const Divider(),
        const ListTile(title: Text('Nguyên liệu đã dùng')),
        for (final c in p['consumption'])
          ListTile(
            dense: true,
            title: Text(c['name']),
            trailing: Text('${c['quantity']} ${c['unit']}'),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 4,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Kho và lợi nhuận'),
        bottom: const TabBar(
          tabs: [
            Tab(text: 'Kho'),
            Tab(text: 'Định mức'),
            Tab(text: 'Chi phí'),
            Tab(text: 'Lợi nhuận'),
          ],
        ),
      ),
      body: Column(
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final e in periodNames.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: _period == e.key,
                  onSelected: (_) {
                    setState(() {
                      _period = e.key;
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
          Expanded(
            child: _error != null
                ? Center(child: Text(_error!))
                : _profit == null
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
                    children: [
                      _stockTab(),
                      _recipeTab(),
                      _expenseTab(),
                      _profitTab(),
                    ],
                  ),
          ),
        ],
      ),
    ),
  );
}
