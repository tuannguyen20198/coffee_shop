import 'package:coffee_shop/main.dart';
import 'package:coffee_shop/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formatPrice thêm dấu chấm hàng nghìn', () {
    expect(formatPrice(5000), '5.000đ');
    expect(formatPrice(29000), '29.000đ');
    expect(formatPrice(1250000), '1.250.000đ');
  });

  testWidgets('Thêm món vào giỏ và xem tổng tiền', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final cart = Cart();
    await tester.pumpWidget(CoffeeShopApp(cart: cart));

    expect(find.text('Cà phê sữa đá'), findsOneWidget);

    await tester.tap(find.byKey(const Key('add_cf-sua-da')));
    await tester.pump();
    expect(cart.totalQuantity, 1);
    expect(find.text('1 món • 29.000đ'), findsOneWidget);

    await tester.tap(find.byKey(const Key('add_croissant')));
    await tester.pumpAndSettle();
    expect(find.text('2 món • 57.000đ'), findsOneWidget);

    await tester.tap(find.byKey(const Key('cart_bar')));
    await tester.pumpAndSettle();
    expect(find.text('Giỏ hàng'), findsOneWidget);
    // 57.000đ + 15.000đ phí giao hàng
    expect(find.text('72.000đ'), findsOneWidget);
  });
}
