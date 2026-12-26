// Gọi món cho một bàn: chạm món để thêm, chạm dòng để thêm topping, rồi Gửi món.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';
import 'pos_models.dart';
import 'product_widgets.dart';

class AddItemsScreen extends StatefulWidget {
  const AddItemsScreen({
    super.key,
    required this.api,
    required this.menu,
    required this.tableId,
    required this.tableName,
  });
  final ApiClient api;
  final PosMenu menu;
  final int tableId;
  final String tableName;

  @override
  State<AddItemsScreen> createState() => _AddItemsScreenState();
}

class _AddItemsScreenState extends State<AddItemsScreen> {
  final _cart = PosCart();
  int? _categoryId;
  bool _busy = false;

  @override
  void dispose() {
    _cart.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.api.post('/pos/tables/${widget.tableId}/items', {
        'request_id': _cart.requestId,
        'items': [for (final l in _cart.lines) l.toJson()],
      });
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final menu = widget.menu;
    final products = [
      for (final p in menu.products)
        if (!p.hidden &&
            !p.unavailable &&
            (_categoryId == null || p.categoryId == _categoryId))
          p,
    ];
    Widget chip(int? id, String name) => Padding(
      padding: const EdgeInsets.all(4),
      child: ChoiceChip(
        label: Text(name),
        selected: _categoryId == id,
        onSelected: (_) => setState(() => _categoryId = id),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text('Gọi món · ${widget.tableName}')),
      body: SafeArea(
        child: Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  chip(null, 'Tất cả'),
                  for (final c in menu.categories) chip(c.id, c.name),
                ],
              ),
            ),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.all(8),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 180,
                  mainAxisExtent: 150,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemCount: products.length,
                itemBuilder: (_, i) => ProductTile(products[i], _cart.add),
              ),
            ),
            ListenableBuilder(
              listenable: _cart,
              builder: (context, _) => Column(
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 180),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final (i, line) in _cart.lines.indexed)
                          ListTile(
                            key: Key('add_line_$i'),
                            dense: true,
                            title: Text(
                              '${line.quantity} × ${line.product.name}',
                            ),
                            subtitle: Text(
                              line.plain
                                  ? 'Chạm để thêm topping'
                                  : line.description,
                            ),
                            onTap: () => showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              useSafeArea: true,
                              builder: (_) =>
                                  LineSheet(_cart, line, menu.toppings),
                            ),
                            trailing: IconButton(
                              tooltip: 'Bớt',
                              onPressed: () =>
                                  _cart.setQuantity(line, line.quantity - 1),
                              icon: const Icon(Icons.remove_circle_outline),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        key: const Key('send_items'),
                        onPressed: _busy || _cart.lines.isEmpty ? null : _send,
                        child: Text(
                          'Gửi món (${_cart.count}) · ${formatPrice(_cart.total)}',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
