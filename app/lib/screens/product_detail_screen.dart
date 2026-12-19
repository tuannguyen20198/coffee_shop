// Màn 4 — Chi tiết món (UC04). Theo docs/dac-ta/man-hinh.md mục 4, hình phác docs/wireframe/chi-tiet-mon.html,
// docs/api.md việc 23 (GET /menu/products/{id}).
// - Chọn size, đá, đường (chọn sẵn mức mặc định server trả), số lượng.
// - Giá trên nút "Thêm vào giỏ" đổi theo lựa chọn — CHỈ ĐỂ XEM; server tính tiền thật khi đặt đơn.
// - Món tạm hết (is_available: false): hiện "Món tạm hết", khóa lựa chọn và nút.
// - 4 trạng thái như Trang chủ: đang tải, có món, không có món (404), lỗi (Thử lại).
// - Bấm "Thêm vào giỏ": bỏ món (kèm size, đá, đường, số lượng) vào giỏ trên máy, hiện thông báo ngắn, ở lại màn.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../cart.dart';
import '../menu.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

class ProductDetailScreen extends StatefulWidget {
  const ProductDetailScreen({
    super.key,
    required this.api,
    required this.cart,
    required this.productId,
    this.name,
  });

  static const String title = 'Chi tiết món';

  final ApiClient api;

  /// Giỏ hàng trên máy: "Thêm vào giỏ" bỏ món vào đây.
  final CartController cart;
  final int productId;

  /// Tên món đã biết từ Trang chủ, để thanh tiêu đề có tên ngay trong lúc tải.
  final String? name;

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  MenuProduct? _product;
  bool _loading = true;
  ApiException? _error;
  final Map<OptionGroup, MenuOption?> _chosen = {};
  int _quantity = 1;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final product = await fetchProduct(widget.api, widget.productId);
      if (!mounted) return;
      setState(() {
        _product = product;
        _loading = false;
        for (final g in OptionGroup.values) {
          final options = product.options[g]!;
          _chosen[g] = options.where((o) => o.isDefault).firstOrNull;
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  /// Các nhóm món này có (bánh không có size / đá / đường).
  List<OptionGroup> get _groups => [
    for (final g in OptionGroup.values)
      if (_product!.options[g]!.isNotEmpty) g,
  ];

  bool get _allChosen => _groups.every((g) => _chosen[g] != null);

  void _addToCart() {
    final product = _product!;
    widget.cart.add(product, {
      for (final e in _chosen.entries) e.key: ?e.value,
    }, _quantity);
    final size = _chosen[OptionGroup.size];
    final what = [if (_quantity > 1) '$_quantity', product.name].join(' ');
    final message = size == null
        ? 'Đã thêm $what vào giỏ'
        : 'Đã thêm $what, size ${size.name} vào giỏ';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    final product = _product;
    if (_loading && product == null) {
      body = const Center(
        key: Key('detail_loading'),
        child: CircularProgressIndicator(),
      );
    } else if (_error != null && product == null) {
      body = _error!.status == 404
          ? EmptyView(
              key: const Key('detail_not_found'),
              message: _error!.message, // "Không tìm thấy món này." (server)
              icon: Icons.search_off,
            )
          : ErrorView(message: 'Không tải được món', onRetry: _load);
    } else {
      body = _detail(context, product!);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(product?.name ?? widget.name ?? ProductDetailScreen.title),
      ),
      body: body,
      bottomNavigationBar: product == null ? null : _bottomBar(product),
    );
  }

  Widget _detail(BuildContext context, MenuProduct product) {
    final theme = Theme.of(context);
    final enabled = product.isAvailable;
    return ListView(
      key: const Key('detail_body'),
      padding: const EdgeInsets.all(16),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: product.imageUrl == null
                ? _ImagePlaceholder()
                : Image.network(
                    product.imageUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _ImagePlaceholder(),
                  ),
          ),
        ),
        const SizedBox(height: 16),
        Text(product.name, style: theme.textTheme.headlineSmall),
        if (product.description != null) ...[
          const SizedBox(height: 4),
          Text(product.description!, style: theme.textTheme.bodyMedium),
        ],
        if (!enabled) ...[
          const SizedBox(height: 12),
          Container(
            key: const Key('sold_out_banner'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Món tạm hết',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
        ],
        for (final g in _groups) ...[
          const SizedBox(height: 16),
          Text(g.label, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final o in product.options[g]!)
                ChoiceChip(
                  key: Key('option_${o.id}'),
                  label: Text(
                    o.priceDelta == 0
                        ? o.name
                        : '${o.name} · +${formatPrice(o.priceDelta)}',
                  ),
                  selected: _chosen[g]?.id == o.id,
                  onSelected: enabled
                      ? (_) => setState(() => _chosen[g] = o)
                      : null,
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text('Số lượng', style: theme.textTheme.titleMedium),
            ),
            QuantityStepper(
              quantity: _quantity,
              onRemove: enabled && _quantity > 1
                  ? () => setState(() => _quantity--)
                  : null,
              onAdd: enabled && _quantity < maxCartQuantity
                  ? () => setState(() => _quantity++)
                  : null,
            ),
          ],
        ),
        if (enabled && !_allChosen) ...[
          const SizedBox(height: 12),
          Text(
            'Bạn chọn đủ size, đá, đường rồi thêm vào giỏ nhé',
            key: const Key('choose_all_hint'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }

  Widget _bottomBar(MenuProduct product) {
    final chosen = _chosen.values.whereType<MenuOption>();
    final label = product.isAvailable
        ? 'Thêm vào giỏ · ${formatPrice(previewPrice(product, chosen, _quantity))}'
        : 'Món tạm hết';
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: PrimaryButton(
          key: const Key('add_to_cart_button'),
          label: label,
          onPressed: product.isAvailable && _allChosen ? _addToCart : null,
        ),
      ),
    );
  }
}

class _ImagePlaceholder extends StatelessWidget {
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.of(context).imagePlaceholder,
    child: Center(
      child: Icon(
        Icons.local_cafe_outlined,
        size: 48,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}
