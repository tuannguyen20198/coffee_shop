// Giỏ hàng: giỏ trên máy (CartController), nút giỏ ở Trang chủ, màn Giỏ hàng với máy chủ giả (việc 8).
import 'dart:convert';

import 'package:caphe_go/api_client.dart';
import 'package:caphe_go/cart.dart';
import 'package:caphe_go/main.dart';
import 'package:caphe_go/menu.dart';
import 'package:caphe_go/screens/cart_screen.dart';
import 'package:caphe_go/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

String vnd(String digits) => '$digits\u00A0đ';

MenuProduct sampleProduct(int id) =>
    MenuProduct.fromJson(sampleProducts()[id])!;

/// Chọn tùy chọn theo mã: {size, đá, đường}.
Map<OptionGroup, MenuOption> pick(MenuProduct p, List<int> ids) => {
  for (final g in OptionGroup.values)
    for (final o in p.options[g]!)
      if (ids.contains(o.id)) g: o,
};

void main() {
  group('CartController (giỏ trên máy)', () {
    test('mỗi dòng giữ món, size, đá, đường, số lượng; trùng thì gộp', () {
      final cart = CartController();
      final coffee = sampleProduct(2);
      cart.add(coffee, pick(coffee, [29, 26, 31]), 2);
      cart.add(coffee, pick(coffee, [29, 26, 31]), 1);
      cart.add(coffee, pick(coffee, [28, 27, 32]), 1);
      cart.add(sampleProduct(19), {}, 1);

      expect(cart.items.length, 3);
      final first = cart.items.first;
      expect(first.productName, 'Cà phê sữa đá');
      expect(first.size!.name, 'L');
      expect(first.ice!.name, 'Ít đá');
      expect(first.sugar!.name, 'Ít đường');
      expect(first.quantity, 3);
      expect(first.optionsLabel, 'Size L · Ít đá · Ít đường');
      expect(cart.items.last.optionsLabel, '');
      expect(cart.count, 5);
      // Gửi lên server không có giá.
      expect(first.toRequest(), {
        'product_id': 2,
        'option_ids': [29, 26, 31],
        'quantity': 3,
      });
    });

    test('số lượng luôn trong 1–20; xóa được dòng', () {
      final cart = CartController();
      final cake = sampleProduct(19);
      cart.add(cake, {}, 15);
      cart.add(cake, {}, 10);
      expect(cart.items.single.quantity, 20);
      cart.setQuantity(0, 0);
      expect(cart.items.single.quantity, 1);
      cart.setQuantity(0, 99);
      expect(cart.items.single.quantity, 20);
      cart.removeAt(0);
      expect(cart.isEmpty, isTrue);
    });
  });

  group('Trang chủ → Chi tiết món → Giỏ hàng', () {
    late FakeAuthServer server;

    Future<void> openApp(WidgetTester tester) async {
      usePhoneSize(tester);
      server = FakeAuthServer()..accept(sampleSession());
      await tester.pumpWidget(
        CaPheGoApp(
          httpClient: server.client,
          sessionStore: MemorySessionStore(sampleSession()),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Thêm vào giỏ ở Chi tiết món → nút giỏ đếm số món, mở Giỏ hàng '
        'thấy size/đá/đường, tiền do server tính', (tester) async {
      await openApp(tester);
      expect(find.byKey(const Key('cart_button')), findsOneWidget);
      expect(find.byKey(const Key('cart_count')), findsNothing);

      await tester.tap(find.byKey(const Key('product_2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('option_29'))); // size L
      await tester.pump();
      final plus = find.byKey(const Key('qty_plus'));
      await tester.scrollUntilVisible(
        plus,
        100,
        scrollable: find.descendant(
          of: find.byKey(const Key('detail_body')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(plus);
      await tester.pump();
      await tester.tap(find.byKey(const Key('add_to_cart_button')));
      await tester.pump();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cart_count')), findsOneWidget);
      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.byKey(const Key('cart_button')));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Giỏ hàng'), findsOneWidget);
      expect(find.text('Cà phê sữa đá'), findsOneWidget);
      expect(
        find.text('Size L · Đá bình thường · Đường bình thường'),
        findsOneWidget,
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('cart_line_total_0'))).data,
        vnd('78.000'),
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('cart_total'))).data,
        vnd('78.000'),
      );

      final sent = jsonDecode(server.to('/orders/quote').last.body) as Map;
      expect(sent, {
        'items': [
          {
            'product_id': 2,
            'option_ids': [29, 27, 32],
            'quantity': 2,
          },
        ],
      });
      expect(tester.takeException(), isNull);
    });

    testWidgets('giỏ trống: nút Xem thực đơn về Trang chủ', (tester) async {
      await openApp(tester);
      await tester.tap(find.byKey(const Key('cart_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cart_empty')), findsOneWidget);
      expect(find.byKey(const Key('checkout_button')), findsNothing);
      expect(server.to('/orders/quote'), isEmpty);

      await tester.tap(find.text('Xem thực đơn'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('menu_grid')), findsOneWidget);
    });
  });

  group('Màn Giỏ hàng', () {
    late FakeAuthServer server;
    late CartController cart;

    Future<void> openCart(
      WidgetTester tester, {
      void Function(CartController cart)? fill,
    }) async {
      usePhoneSize(tester);
      server = FakeAuthServer()..accept(sampleSession());
      final api = ApiClient(
        httpClient: server.client,
        store: MemorySessionStore(sampleSession()),
      );
      await api.restoreSession();
      cart = CartController();
      if (fill != null) {
        fill(cart);
      } else {
        final coffee = sampleProduct(2);
        cart.add(coffee, pick(coffee, [28, 26, 31]), 2); // 2 × 29.000
        cart.add(sampleProduct(19), {}, 1); // 1 × 35.000
      }
      await tester.pumpWidget(themed(CartScreen(api: api, cart: cart)));
      await tester.pumpAndSettle();
    }

    String textOf(WidgetTester tester, String key) =>
        tester.widget<Text>(find.byKey(Key(key))).data!;

    Finder inLine(int index, String key) => find.descendant(
      of: find.byKey(Key('cart_line_$index')),
      matching: find.byKey(Key(key)),
    );

    bool enabled(WidgetTester tester, Finder f) =>
        tester.widget<IconButton>(f).onPressed != null;

    Future<void> enterVoucher(WidgetTester tester, String code) async {
      await tester.enterText(find.byKey(const Key('voucher_field')), code);
      await tester.tap(find.byKey(const Key('voucher_apply')));
      await tester.pumpAndSettle();
    }

    testWidgets('hiện món kèm size, đá, đường; bánh không có dòng tùy chọn', (
      tester,
    ) async {
      await openCart(tester);
      expect(textOf(tester, 'cart_options_0'), 'Size M · Ít đá · Ít đường');
      expect(find.byKey(const Key('cart_options_1')), findsNothing);
      expect(textOf(tester, 'cart_line_total_0'), vnd('58.000'));
      expect(textOf(tester, 'cart_line_total_1'), vnd('35.000'));
      expect(textOf(tester, 'cart_total'), vnd('93.000'));
    });

    testWidgets('đổi số lượng 1–20: hỏi lại server, nút khóa ở 1 và 20', (
      tester,
    ) async {
      await openCart(tester);
      final minus = inLine(1, 'qty_minus');
      final plus = inLine(1, 'qty_plus');
      expect(enabled(tester, minus), isFalse, reason: 'đang 1, không bớt');

      await tester.tap(plus);
      await tester.pumpAndSettle();
      expect(textOf(tester, 'cart_line_total_1'), vnd('70.000'));
      expect(textOf(tester, 'cart_total'), vnd('128.000'));

      for (var i = 0; i < 25; i++) {
        if (!enabled(tester, plus)) break;
        await tester.tap(plus);
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(cart.items[1].quantity, 20);
      expect(enabled(tester, plus), isFalse, reason: 'tối đa 20');
      final sent = jsonDecode(server.to('/orders/quote').last.body) as Map;
      expect((sent['items'] as List)[1]['quantity'], 20);
    });

    testWidgets('xóa món; xóa hết thì hiện giỏ trống', (tester) async {
      await openCart(tester);
      await tester.tap(find.byKey(const Key('cart_remove_0')));
      await tester.pumpAndSettle();
      expect(find.text('Cà phê sữa đá'), findsNothing);
      expect(textOf(tester, 'cart_total'), vnd('35.000'));

      await tester.tap(find.byKey(const Key('cart_remove_0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cart_empty')), findsOneWidget);
      expect(find.text('Xem thực đơn'), findsOneWidget);
    });

    testWidgets('mã GIAM20K: số tiền giảm lấy từ server, gửi mã lên việc 8', (
      tester,
    ) async {
      await openCart(tester);
      // Server giả cho giảm số lẻ: app hiện đúng số server trả, không tự tính.
      server.vouchers['GIAM20K'] = 12345;
      await enterVoucher(tester, 'GIAM20K');

      expect(textOf(tester, 'cart_subtotal'), vnd('93.000'));
      expect(textOf(tester, 'cart_voucher_discount'), '−${vnd('12.345')}');
      expect(textOf(tester, 'cart_total'), vnd('80.655'));
      expect(find.text('Đã áp dụng mã GIAM20K'), findsOneWidget);
      final sent = jsonDecode(server.to('/orders/quote').last.body) as Map;
      expect(sent['voucher_code'], 'GIAM20K');
      expect(sent['items'], isNot(contains(containsPair('price', anything))));

      // Đổi số lượng vẫn giữ mã.
      await tester.tap(inLine(1, 'qty_plus'));
      await tester.pumpAndSettle();
      expect(
        (jsonDecode(server.to('/orders/quote').last.body)
            as Map)['voucher_code'],
        'GIAM20K',
      );

      // Bỏ mã.
      await tester.tap(find.byKey(const Key('voucher_remove')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cart_voucher_discount')), findsNothing);
      expect(textOf(tester, 'cart_total'), vnd('128.000'));
    });

    testWidgets('mã sai hoặc hết hạn: câu tiếng Việt của server dưới ô, '
        'không giảm', (tester) async {
      await openCart(tester);
      await enterVoucher(tester, 'SAIMA');
      expect(find.text('Không có mã giảm giá này.'), findsOneWidget);
      expect(find.byKey(const Key('cart_voucher_discount')), findsNothing);
      expect(textOf(tester, 'cart_total'), vnd('93.000'));

      await enterVoucher(tester, 'HETHAN10');
      expect(
        find.text('Mã giảm giá đã hết hạn hoặc chưa tới ngày dùng.'),
        findsOneWidget,
      );
      expect(find.text('Không có mã giảm giá này.'), findsNothing);
      expect(find.byKey(const Key('cart_voucher_discount')), findsNothing);

      // Ô trống: nhắc nhập, không hỏi server.
      final before = server.requests.length;
      await enterVoucher(tester, '  ');
      expect(find.text('Bạn nhập mã giảm giá nhé'), findsOneWidget);
      expect(server.requests.length, before);
    });

    testWidgets('mất mạng: ghi "Tổng tiền tính khi đặt", không hiện giá dòng; '
        'áp mã báo mất mạng dưới ô', (tester) async {
      await openCart(
        tester,
        fill: (cart) => cart.add(sampleProduct(19), {}, 1),
      );
      server.offline = true;
      await tester.tap(inLine(0, 'qty_plus'));
      await tester.pumpAndSettle();
      expect(find.text('Tổng tiền tính khi đặt'), findsOneWidget);
      expect(find.byKey(const Key('cart_line_total_0')), findsNothing);
      expect(find.byKey(const Key('cart_total')), findsNothing);

      await enterVoucher(tester, 'GIAM20K');
      expect(find.text('Mất mạng, thử lại'), findsOneWidget);
    });

    testWidgets('server báo món đã hết: gắn "Đã hết" vào dòng đó', (
      tester,
    ) async {
      await openCart(tester);
      server.unavailable = {19};
      await tester.tap(inLine(0, 'qty_plus'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cart_sold_out_1')), findsOneWidget);
      expect(find.byKey(const Key('cart_sold_out_0')), findsNothing);
      expect(find.text('Tổng tiền tính khi đặt'), findsOneWidget);

      await tester.tap(find.byKey(const Key('cart_remove_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cart_sold_out_0')), findsNothing);
      expect(textOf(tester, 'cart_total'), vnd('87.000'));
    });

    testWidgets('nút Thanh toán mở màn Thanh toán, mang theo mã đang dùng', (
      tester,
    ) async {
      await openCart(tester);
      await enterVoucher(tester, 'GIAM20K');
      await tester.tap(find.byKey(const Key('checkout_button')));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Thanh toán'), findsOneWidget);
      expect(find.text('Mã giảm giá: GIAM20K'), findsOneWidget);
      expect(find.text('Sắp có'), findsNothing);
    });
  });
}
