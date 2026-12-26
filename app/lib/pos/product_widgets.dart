// Ô món và bảng chọn topping, dùng chung cho quầy và trang khách.
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import 'pos_models.dart';

class ProductTile extends StatelessWidget {
  const ProductTile(this.product, this.onAdd, {super.key, this.onLongPress});
  final PosProduct product;
  final void Function(PosProduct) onAdd;

  /// Ở quầy: nhấn giữ để báo hết món.
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final noImage = ColoredBox(
      color: colors.primaryContainer,
      child: Center(
        child: Icon(
          Icons.rice_bowl,
          size: 44,
          color: colors.onPrimaryContainer,
        ),
      ),
    );
    final url = product.imageUrl;
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        key: Key('pos_product_${product.id}'),
        onTap: () => onAdd(product),
        onLongPress: onLongPress,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  url == null
                      ? noImage
                      : Image.network(
                          url,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => noImage,
                        ),
                  if (product.unavailable)
                    ColoredBox(
                      color: colors.scrim.withValues(alpha: 0.6),
                      child: Center(
                        child: Text(
                          product.soldOut ? 'Hết hôm nay' : 'Hết suất',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: colors.surface,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          product.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (product.comboItems.isNotEmpty)
                          Text(
                            'Gồm: ${product.comboText}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        Text(
                          [
                            formatPrice(product.price),
                            if (!product.unavailable &&
                                product.remaining != null)
                              'còn ${product.remaining}',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Chỉ để nhìn: chạm đâu trên ô cũng thêm món.
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: colors.primary,
                    child: Icon(Icons.add, size: 20, color: colors.onPrimary),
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

/// Topping, số lượng và ghi chú của một dòng.
class LineSheet extends StatelessWidget {
  const LineSheet(this.cart, this.line, this.toppings, {super.key});
  final PosCart cart;
  final CartLine line;
  final List<PosTopping> toppings;

  void _set(PosTopping t, int quantity) {
    if (quantity <= 0) {
      line.toppings.remove(t);
    } else if (quantity <= 20) {
      line.toppings[t] = quantity;
    }
    cart.changed();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: cart,
    builder: (context, _) => ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(16),
      children: [
        Text(line.product.name, style: Theme.of(context).textTheme.titleLarge),
        if (line.product.comboItems.isNotEmpty)
          Text('Gồm: ${line.product.comboText}'),
        for (final t in toppings)
          if (!t.hidden)
            ListTile(
              key: Key('pos_topping_${t.id}'),
              title: Text(t.name),
              subtitle: Text(t.price == 0 ? 'Miễn phí' : formatPrice(t.price)),
              onTap: () => _set(t, (line.toppings[t] ?? 0) + 1),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Bớt ${t.name}',
                    onPressed: () => _set(t, (line.toppings[t] ?? 0) - 1),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text('${line.toppings[t] ?? 0}'),
                  IconButton(
                    tooltip: 'Thêm ${t.name}',
                    onPressed: () => _set(t, (line.toppings[t] ?? 0) + 1),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ),
        Wrap(
          spacing: 8,
          children: [
            for (final note in quickNotes)
              FilterChip(
                label: Text(note),
                selected: line.notes.contains(note),
                onSelected: (on) {
                  on ? line.notes.add(note) : line.notes.remove(note);
                  cart.changed();
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('pos_line_done'),
          onPressed: () => Navigator.pop(context),
          child: Text('Xong · ${formatPrice(line.total)}'),
        ),
      ],
    ),
  );
}
