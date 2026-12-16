import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../widgets.dart';

const freeShippingFrom = 100000;
const shippingFee = 15000;

class CartScreen extends StatelessWidget {
  const CartScreen({super.key, required this.cart});

  final Cart cart;

  Future<void> _checkout(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Text('🎉', style: TextStyle(fontSize: 48)),
        title: const Text('Đặt hàng thành công!'),
        content: const Text(
          'Cảm ơn bạn. Đồ uống sẽ được chuẩn bị ngay ☕',
          textAlign: TextAlign.center,
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Tuyệt vời'),
          ),
        ],
      ),
    );
    cart.clear();
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: cart,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text(
            'Giỏ hàng',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        body: cart.isEmpty ? const _EmptyCart() : _CartList(cart: cart),
        bottomNavigationBar: cart.isEmpty
            ? null
            : _Summary(cart: cart, onCheckout: () => _checkout(context)),
      ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('🛒', style: TextStyle(fontSize: 72)),
          const SizedBox(height: 12),
          Text(
            'Giỏ hàng đang trống',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Quay lại menu'),
          ),
        ],
      ),
    );
  }
}

class _CartList extends StatelessWidget {
  const _CartList({required this.cart});

  final Cart cart;

  @override
  Widget build(BuildContext context) {
    final items = cart.items;
    final textTheme = Theme.of(context).textTheme;
    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, i) {
        final item = items[i];
        final p = item.product;
        return Dismissible(
          key: ValueKey(p.id),
          direction: DismissDirection.endToStart,
          onDismissed: (_) => cart.remove(p),
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 24),
            decoration: BoxDecoration(
              color: Colors.red.shade400,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(Icons.delete_outline, color: Colors.white),
          ),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  ProductEmoji(product: p, size: 26),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatPrice(item.total),
                          style: textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  QuantityStepper(
                    quantity: item.quantity,
                    onAdd: () => cart.add(p),
                    onRemove: () => cart.decrease(p),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.cart, required this.onCheckout});

  final Cart cart;
  final VoidCallback onCheckout;

  @override
  Widget build(BuildContext context) {
    final subtotal = cart.totalPrice;
    final shipping = subtotal >= freeShippingFrom ? 0 : shippingFee;
    final textTheme = Theme.of(context).textTheme;

    Widget line(String label, String value, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(
            label,
            style: bold
                ? textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)
                : textTheme.bodyMedium,
          ),
          const Spacer(),
          Text(
            value,
            style: bold
                ? textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.primary,
                  )
                : textTheme.bodyMedium,
          ),
        ],
      ),
    );

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 16)],
      ),
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            line('Tạm tính (${cart.totalQuantity} món)', formatPrice(subtotal)),
            line(
              'Phí giao hàng',
              shipping == 0 ? 'Miễn phí' : formatPrice(shipping),
            ),
            const Divider(height: 20),
            line('Tổng cộng', formatPrice(subtotal + shipping), bold: true),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('checkout_button'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
                onPressed: onCheckout,
                child: const Text(
                  'Đặt hàng',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
