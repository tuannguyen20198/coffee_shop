// Quản lý thực đơn (chủ quán): thêm / đổi tên / xóa nhóm, thêm / sửa món và topping, ẩn khi hết hàng.
// Món không xóa hẳn vì đơn cũ còn trỏ tới: ẩn đi thì không bán nữa.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';
import 'discounts_tab.dart';
import 'pos_models.dart';
import 'staff_tab.dart';

class MenuAdminScreen extends StatefulWidget {
  const MenuAdminScreen({super.key, required this.api, required this.isOwner});
  final ApiClient api;
  final bool isOwner; // chỉ chủ quán quản lý nhân viên

  @override
  State<MenuAdminScreen> createState() => _MenuAdminScreenState();
}

class _MenuAdminScreenState extends State<MenuAdminScreen> {
  PosMenu? _menu;
  String? _error;
  bool _sorting = false; // đang đổi thứ tự: hiện mũi tên thay cho công tắc

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final menu = PosMenu(await widget.api.get('/pos/menu'));
      if (mounted) {
        setState(() {
          _menu = menu;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _toggle(String path, bool hidden) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.api.send('PATCH', path, body: {'is_hidden': hidden});
      await _load();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  /// Đổi chỗ hai mã trong danh sách rồi lưu cả thứ tự.
  Future<void> _swap(String path, List<int> ids, int a, int b) async {
    final messenger = ScaffoldMessenger.of(context);
    final i = ids.indexOf(a);
    final j = ids.indexOf(b);
    ids[i] = b;
    ids[j] = a;
    try {
      await widget.api.send('PUT', path, body: {'ids': ids});
      await _load();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  /// Hai mũi tên lên / xuống cho phần tử [id] trong nhóm anh em [siblings].
  List<Widget> _arrows(String kind, int id, List<int> siblings, List<int> all) {
    final at = siblings.indexOf(id);
    final path =
        '/pos/admin/${kind == 'product' ? 'products' : 'categories'}/order';
    return [
      IconButton(
        key: Key('up_${kind}_$id'),
        tooltip: 'Đưa lên',
        onPressed: at == 0
            ? null
            : () => _swap(path, [...all], id, siblings[at - 1]),
        icon: const Icon(Icons.arrow_upward),
      ),
      IconButton(
        key: Key('down_${kind}_$id'),
        tooltip: 'Đưa xuống',
        onPressed: at == siblings.length - 1
            ? null
            : () => _swap(path, [...all], id, siblings[at + 1]),
        icon: const Icon(Icons.arrow_downward),
      ),
    ];
  }

  void _renameCategory(PosCategory c) => _edit(
    _EditDialog(
      api: widget.api,
      title: 'Đổi tên nhóm',
      path: '/pos/admin/categories/${c.id}',
      create: false,
      name: c.name,
      withPrice: false,
    ),
  );

  Future<void> _deleteCategory(PosCategory c) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Xóa nhóm “${c.name}”?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Không xóa'),
          ),
          FilledButton(
            key: const Key('delete_category_confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.send('DELETE', '/pos/admin/categories/${c.id}');
      await _load();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _edit(Widget dialog) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => dialog,
    );
    if (saved == true && mounted) await _load();
  }

  void _editProduct([PosProduct? p]) => _edit(
    _EditDialog(
      api: widget.api,
      title: p == null ? 'Thêm món' : 'Sửa món',
      path: p == null ? '/pos/admin/products' : '/pos/admin/products/${p.id}',
      create: p == null,
      name: p?.name ?? '',
      price: p?.price,
      imageUrl: p?.imageUrl,
      dailyLimit: p?.dailyLimit,
      earnsPoint: p?.earnsPoint ?? false,
      combo: {for (final c in p?.comboItems ?? []) c.productId: c.quantity},
      // Combo không lồng nhau, món đang nằm trong combo khác cũng không thành combo được.
      parts:
          _menu!.products.any(
            (x) => x.comboItems.any((c) => c.productId == p?.id),
          )
          ? const []
          : [
              for (final x in _menu!.products)
                if (x.id != p?.id && x.comboItems.isEmpty) x,
            ],
      withImage: true,
      categories: _menu!.categories,
      categoryId: p?.categoryId ?? _menu!.categories.firstOrNull?.id,
    ),
  );

  void _editTopping([PosTopping? t]) => _edit(
    _EditDialog(
      api: widget.api,
      title: t == null ? 'Thêm topping' : 'Sửa topping',
      path: t == null ? '/pos/admin/toppings' : '/pos/admin/toppings/${t.id}',
      create: t == null,
      name: t?.name ?? '',
      price: t?.price,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final menu = _menu;
    return DefaultTabController(
      length: widget.isOwner ? 4 : 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Quản lý thực đơn'),
          bottom: TabBar(
            tabs: [
              const Tab(text: 'Món'),
              const Tab(text: 'Topping'),
              const Tab(text: 'Giảm giá'),
              if (widget.isOwner) const Tab(text: 'Nhân viên'),
            ],
          ),
        ),
        body: _error != null
            ? Center(child: Text(_error!))
            : menu == null
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      FilledButton(
                        key: const Key('add_product'),
                        onPressed: menu.categories.isEmpty
                            ? null
                            : _editProduct,
                        child: const Text('Thêm món'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        key: const Key('add_category'),
                        onPressed: () => _edit(
                          _EditDialog(
                            api: widget.api,
                            title: 'Thêm nhóm món',
                            path: '/pos/admin/categories',
                            create: true,
                            withPrice: false,
                          ),
                        ),
                        child: const Text('Thêm nhóm món'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const Key('sort_mode'),
                        onPressed: () => setState(() => _sorting = !_sorting),
                        icon: Icon(_sorting ? Icons.check : Icons.swap_vert),
                        label: Text(_sorting ? 'Xong' : 'Sắp xếp thứ tự'),
                      ),
                      for (final c in menu.categories) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  c.name,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                              ),
                              if (_sorting)
                                ..._arrows(
                                  'category',
                                  c.id,
                                  [for (final x in menu.categories) x.id],
                                  [for (final x in menu.categories) x.id],
                                ),
                              IconButton(
                                key: Key('rename_category_${c.id}'),
                                tooltip: 'Đổi tên nhóm',
                                onPressed: () => _renameCategory(c),
                                icon: const Icon(Icons.edit),
                              ),
                              // Chỉ nhóm trống mới xóa được (món không xóa hẳn).
                              if (!menu.products.any(
                                (p) => p.categoryId == c.id,
                              ))
                                IconButton(
                                  key: Key('delete_category_${c.id}'),
                                  tooltip: 'Xóa nhóm trống',
                                  onPressed: () => _deleteCategory(c),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                            ],
                          ),
                        ),
                        for (final p in menu.products)
                          if (p.categoryId == c.id)
                            ListTile(
                              key: Key('admin_product_${p.id}'),
                              title: Text(p.name),
                              subtitle: Text(
                                '${formatPrice(p.price)}'
                                '${p.comboItems.isEmpty ? '' : ' · combo: ${p.comboText}'}'
                                '${p.earnsPoint ? ' · tích điểm' : ''}'
                                '${p.hidden ? ' · đang ẩn' : ''}'
                                '${p.soldOut ? ' · hết hôm nay' : ''}'
                                '${p.dailyLimit == null ? '' : ' · còn ${p.remaining}/${p.dailyLimit} suất'}',
                              ),
                              onTap: () => _editProduct(p),
                              trailing: _sorting
                                  ? Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: _arrows(
                                        'product',
                                        p.id,
                                        [
                                          for (final x in menu.products)
                                            if (x.categoryId == c.id) x.id,
                                        ],
                                        [for (final x in menu.products) x.id],
                                      ),
                                    )
                                  : Switch(
                                      value: !p.hidden,
                                      onChanged: (on) => _toggle(
                                        '/pos/admin/products/${p.id}',
                                        !on,
                                      ),
                                    ),
                            ),
                      ],
                    ],
                  ),
                  ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      FilledButton(
                        onPressed: _editTopping,
                        child: const Text('Thêm topping'),
                      ),
                      for (final t in menu.toppings)
                        ListTile(
                          title: Text(t.name),
                          subtitle: Text(
                            '${t.price == 0 ? 'Miễn phí' : formatPrice(t.price)}${t.hidden ? ' · đang ẩn' : ''}',
                          ),
                          onTap: () => _editTopping(t),
                          trailing: Switch(
                            value: !t.hidden,
                            onChanged: (on) =>
                                _toggle('/pos/admin/toppings/${t.id}', !on),
                          ),
                        ),
                    ],
                  ),
                  DiscountsTab(api: widget.api, products: menu.products),
                  if (widget.isOwner) StaffTab(api: widget.api),
                ],
              ),
      ),
    );
  }
}

class _EditDialog extends StatefulWidget {
  const _EditDialog({
    required this.api,
    required this.title,
    required this.path,
    required this.create,
    this.name = '',
    this.price,
    this.imageUrl,
    this.dailyLimit,
    this.earnsPoint = false,
    this.combo = const {},
    this.parts = const [],
    this.withPrice = true,
    this.withImage = false,
    this.categories = const [],
    this.categoryId,
  });
  final ApiClient api;
  final String title;
  final String path;
  final bool create;
  final String name;
  final int? price;
  final String? imageUrl;
  final int? dailyLimit; // chỉ món mới có (cùng lúc với ô ảnh)
  final bool earnsPoint;
  final Map<int, int> combo; // mã món bên trong → số lượng
  final List<PosProduct> parts; // món chọn được vào combo
  final bool withPrice;
  final bool withImage;
  final List<PosCategory> categories;
  final int? categoryId;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final _name = TextEditingController(text: widget.name);
  late final _price = TextEditingController(text: '${widget.price ?? ''}');
  late final _image = TextEditingController(text: widget.imageUrl ?? '');
  late final _limit = TextEditingController(text: '${widget.dailyLimit ?? ''}');
  late int? _categoryId = widget.categoryId;
  late bool _point = widget.earnsPoint;
  late final Map<int, int> _combo = {...widget.combo};
  bool _comboChanged = false;

  void _setPart(int id, int quantity) => setState(() {
    _comboChanged = true;
    if (quantity <= 0) {
      _combo.remove(id);
    } else {
      _combo[id] = quantity;
    }
  });
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _image.dispose();
    _limit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final price = int.tryParse(_price.text.trim().replaceAll('.', ''));
    if (_name.text.trim().isEmpty || (widget.withPrice && price == null)) {
      setState(() => _error = 'Cần nhập tên và giá (số đồng).');
      return;
    }
    final limitText = _limit.text.trim();
    final limit = int.tryParse(limitText);
    if (limitText.isNotEmpty && limit == null) {
      setState(() => _error = 'Số suất là số nguyên, hoặc để trống.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.send(
        widget.create ? 'POST' : 'PATCH',
        widget.path,
        body: {
          'name': _name.text.trim(),
          if (widget.withPrice) 'price': price,
          if (_categoryId != null) 'category_id': _categoryId,
          if (widget.withImage && _image.text.trim().isNotEmpty)
            'image_url': _image.text.trim(),
          // Sửa món mà xóa trống ô: gửi null để bỏ giới hạn.
          if (widget.withImage && (limit != null || widget.dailyLimit != null))
            'daily_limit': limit,
          if (widget.withImage) 'earns_point': _point,
          if (_comboChanged)
            'combo_items': [
              for (final e in _combo.entries)
                {'product_id': e.key, 'quantity': e.value},
            ],
        },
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
    title: Text(widget.title),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('edit_name'),
            controller: _name,
            decoration: const InputDecoration(labelText: 'Tên'),
          ),
          if (widget.withPrice) ...[
            const SizedBox(height: 8),
            TextField(
              key: const Key('edit_price'),
              controller: _price,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Giá (đồng)'),
            ),
          ],
          if (widget.categories.isNotEmpty)
            Wrap(
              spacing: 8,
              children: [
                for (final c in widget.categories)
                  ChoiceChip(
                    label: Text(c.name),
                    selected: _categoryId == c.id,
                    onSelected: (_) => setState(() => _categoryId = c.id),
                  ),
              ],
            ),
          if (widget.withImage) ...[
            const SizedBox(height: 8),
            TextField(
              key: const Key('edit_limit'),
              controller: _limit,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Số suất mỗi ngày (để trống: không giới hạn)',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _image,
              decoration: const InputDecoration(
                labelText: 'Địa chỉ ảnh (https://…)',
              ),
            ),
            SwitchListTile(
              key: const Key('edit_point'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Phần cơm: mua được 1 điểm'),
              value: _point,
              onChanged: (v) => setState(() => _point = v),
            ),
            if (widget.parts.isNotEmpty)
              ExpansionTile(
                key: const Key('edit_combo'),
                tilePadding: EdgeInsets.zero,
                title: Text(
                  _combo.isEmpty
                      ? 'Combo: chọn món bên trong'
                      : 'Combo gồm ${_combo.length} món',
                ),
                children: [
                  for (final x in widget.parts)
                    Row(
                      children: [
                        Expanded(child: Text(x.name)),
                        IconButton(
                          key: Key('part_less_${x.id}'),
                          tooltip: 'Bớt',
                          onPressed: _combo[x.id] == null
                              ? null
                              : () => _setPart(x.id, _combo[x.id]! - 1),
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                        Text('${_combo[x.id] ?? 0}'),
                        IconButton(
                          key: Key('part_more_${x.id}'),
                          tooltip: 'Thêm',
                          onPressed: () =>
                              _setPart(x.id, (_combo[x.id] ?? 0) + 1),
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                      ],
                    ),
                ],
              ),
          ],
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context, false),
        child: const Text('Đóng'),
      ),
      FilledButton(
        key: const Key('edit_save'),
        onPressed: _busy ? null : _save,
        child: const Text('Lưu'),
      ),
    ],
  );
}
