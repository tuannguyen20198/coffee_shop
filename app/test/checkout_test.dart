// Thanh toán: kiểm ô (giờ lấy, ghi chú), đặt đơn việc 9 với máy chủ giả, bấm lại chỉ một đơn.
import 'dart:async';
import 'dart:convert';

import 'package:caphe_go/api_client.dart';
import 'package:caphe_go/cart.dart';
import 'package:caphe_go/menu.dart';
import 'package:caphe_go/order.dart';
import 'package:caphe_go/screens/checkout_screen.dart';
import 'package:caphe_go/session.dart';
import 'package:caphe_go/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

String vnd(String digits) => '$digits\u00A0đ';

/// 01:00 UTC = 08:00 giờ Việt Nam ngày 19/12/2026.
final fixedNow = DateTime.utc(2026, 12, 19, 1, 0);

MenuProduct sampleProduct(int id) =>
    MenuProduct.fromJson(sampleProducts()[id])!;

Map<OptionGroup, MenuOption> pick(MenuProduct p, List<int> ids) => {
  for (final g in OptionGroup.values)
    for (final o in p.options[g]!)
      if (ids.contains(o.id)) g: o,
};

void main() {
  group('Kiểm ô (hàm thuần)', () {
    final hours = ShopHours.fallback;

    test('giờ lấy: trống, sai dạng, ngoài 6:30–21:00, đã qua → câu lỗi', () {
      expect(pickupError('', fixedNow, hours), 'Bạn chọn giờ lấy nhé');
      expect(pickupError('7h30', fixedNow, hours), 'Giờ lấy theo dạng 07:30');
      expect(pickupError('25:00', fixedNow, hours), 'Giờ lấy theo dạng 07:30');
      expect(pickupError('06:29', fixedNow, hours), contains('06:30 – 21:00'));
      expect(pickupError('21:01', fixedNow, hours), contains('06:30 – 21:00'));
      expect(pickupError('08:00', fixedNow, hours), contains('sau bây giờ'));
      expect(pickupError('08:01', fixedNow, hours), isNull);
      expect(pickupError('21:00', fixedNow, hours), isNull);
    });

    test(
      'giờ lấy gửi theo giờ Việt Nam, có +07:00, dù máy đặt múi giờ khác',
      () {
        expect(pickupIso('08:15', fixedNow), '2026-12-19T08:15:00+07:00');
        // 23:30 UTC ngày 18 = 06:30 sáng ngày 19 ở Việt Nam.
        expect(
          pickupIso('07:00', DateTime.utc(2026, 12, 18, 23, 30)),
          '2026-12-19T07:00:00+07:00',
        );
        expect(suggestedPickup(fixedNow, hours), '08:15');
        expect(
          suggestedPickup(DateTime.utc(2026, 12, 18, 20), hours),
          '06:30',
          reason: '03:00 sáng → mở cửa',
        );
        expect(
          suggestedPickup(DateTime.utc(2026, 12, 19, 13, 50), hours),
          isNull,
        );
      },
    );

    test('ghi chú tối đa 200 ký tự (không tính khoảng trắng hai đầu)', () {
      expect(noteError('a' * 200), isNull);
      expect(noteError('  ${'a' * 200}  '), isNull);
      expect(noteError('a' * 201), 'Ghi chú tối đa 200 ký tự');
    });

    test(
      'nội dung gửi không có giá; cùng giỏ cùng request_id, đổi giỏ thì mã mới',
      () {
        final cart = CartController()..add(sampleProduct(19), {}, 1);
        Map<String, Object> body(PaymentMethod m) => orderBody(
          items: cart.items,
          pickupAt: '2026-12-19T08:15:00+07:00',
          payment: m,
          note: '  ',
        );
        final b = body(PaymentMethod.cash);
        expect(b.keys, ['items', 'pickup_at', 'payment_method']);
        expect(
          jsonEncode(b),
          isNot(matches(RegExp('price|total|discount|amount'))),
        );

        var n = 0;
        final keeper = RequestIdKeeper(generate: () => 'id-${++n}');
        expect(keeper.idFor(body(PaymentMethod.cash)), 'id-1');
        expect(keeper.idFor(body(PaymentMethod.cash)), 'id-1');
        expect(keeper.idFor(body(PaymentMethod.vietqr)), 'id-2');
        keeper.reset();
        expect(keeper.idFor(body(PaymentMethod.vietqr)), 'id-3');

        expect(
          newRequestId(),
          matches(
            RegExp(
              r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
            ),
          ),
        );
      },
    );
  });

  group('Màn Thanh toán', () {
    late FakeAuthServer server;
    late CartController cart;
    final navigator = GlobalKey<NavigatorState>();

    Future<void> openCheckout(
      WidgetTester tester, {
      String? voucherCode,
    }) async {
      usePhoneSize(tester);
      server = FakeAuthServer()..accept(sampleSession());
      final api = ApiClient(
        httpClient: server.client,
        store: MemorySessionStore(sampleSession()),
      );
      await api.restoreSession();
      final coffee = sampleProduct(2);
      cart = CartController()
        ..add(coffee, pick(coffee, [28, 26, 31]), 2) // 2 × 29.000
        ..add(sampleProduct(19), {}, 1); // 1 × 35.000
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          theme: buildAppTheme(Brightness.light),
          home: const Scaffold(body: Text('Trang chủ giả')),
        ),
      );
      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => CheckoutScreen(
              api: api,
              cart: cart,
              voucherCode: voucherCode,
              now: () => fixedNow,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<Finder> reveal(WidgetTester tester, String key) async {
      final f = find.byKey(Key(key));
      if (f.evaluate().isNotEmpty) {
        // Đã dựng (có thể đang nằm trên mép màn): cuộn cho thấy hẳn rồi mới gõ / bấm.
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        return f;
      }
      await tester.scrollUntilVisible(
        f,
        100,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('checkout_body')),
              matching: find.byType(Scrollable),
            )
            .first, // ô ghi chú nhiều dòng cũng có Scrollable bên trong
      );
      return f;
    }

    Future<void> type(WidgetTester tester, String key, String text) async {
      await tester.enterText(await reveal(tester, key), text);
      await tester.pump();
    }

    String fieldText(WidgetTester tester, String key) =>
        tester.widget<TextField>(find.byKey(Key(key))).controller!.text;

    bool confirmEnabled(WidgetTester tester) =>
        tester
            .widget<FilledButton>(
              find.descendant(
                of: find.byKey(const Key('confirm_button')),
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed !=
        null;

    Iterable<Map<String, dynamic>> orderRequests() => server
        .to('/orders')
        .where((r) => r.method == 'POST')
        .map((r) => jsonDecode(r.body) as Map<String, dynamic>);

    Future<void> confirm(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('confirm_button')));
      await tester.pumpAndSettle();
    }

    testWidgets('tóm tắt món, giờ lấy gợi ý, tiền do server tính', (
      tester,
    ) async {
      await openCheckout(tester);
      expect(find.widgetWithText(AppBar, 'Thanh toán'), findsOneWidget);
      expect(
        find.text('Cà phê sữa đá · Size M · Ít đá · Ít đường × 2'),
        findsOneWidget,
      );
      expect(find.text('Bánh tiramisu × 1'), findsOneWidget);
      expect(fieldText(tester, 'pickup_field'), '08:15');
      expect(find.text('Quán mở 06:30 – 21:00'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('checkout_total'))).data,
        vnd('93.000'),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('nhập sai báo ngay dưới ô; còn lỗi thì không gửi đơn', (
      tester,
    ) async {
      await openCheckout(tester);
      await type(tester, 'pickup_field', '22:00');
      expect(
        find.text('Quán mở 06:30 – 21:00, bạn chọn giờ trong khoảng này nhé'),
        findsOneWidget,
      );
      await type(tester, 'pickup_field', '07:00');
      expect(find.text('Giờ lấy phải sau bây giờ (08:00)'), findsOneWidget);
      await type(tester, 'pickup_field', 'abc');
      expect(find.text('Giờ lấy theo dạng 07:30'), findsOneWidget);

      await type(tester, 'note_field', 'a' * 201);
      expect(find.text('Ghi chú tối đa 200 ký tự'), findsOneWidget);
      expect(find.text('201/200'), findsOneWidget);

      await confirm(tester);
      expect(orderRequests(), isEmpty);

      await type(tester, 'pickup_field', '09:30');
      await type(tester, 'note_field', 'ít ngọt');
      expect(find.text('Giờ lấy theo dạng 07:30'), findsNothing);
      expect(find.text('Ghi chú tối đa 200 ký tự'), findsNothing);
    });

    testWidgets('đặt tiền mặt: không gửi giá/tổng, xóa giỏ, hiện mã đơn, '
        'Về Trang chủ', (tester) async {
      await openCheckout(tester);
      await type(tester, 'note_field', '  ít ngọt giúp em  ');
      await confirm(tester);

      final sent = orderRequests().single;
      expect(sent.keys.toSet(), {
        'request_id',
        'items',
        'pickup_at',
        'payment_method',
        'note',
      });
      expect(sent['pickup_at'], '2026-12-19T08:15:00+07:00');
      expect(sent['payment_method'], 'cash');
      expect(sent['note'], 'ít ngọt giúp em');
      expect(sent['items'], [
        {
          'product_id': 2,
          'option_ids': [28, 26, 31],
          'quantity': 2,
        },
        {'product_id': 19, 'option_ids': <int>[], 'quantity': 1},
      ]);

      expect(cart.isEmpty, isTrue);
      expect(
        tester.widget<SelectableText>(find.byKey(const Key('order_code'))).data,
        'CPG-0007',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('order_total'))).data,
        vnd('93.000'),
      );
      expect(find.text('Giờ lấy: 08:15'), findsOneWidget);

      await tester.tap(find.byKey(const Key('back_home_button')));
      await tester.pumpAndSettle();
      expect(find.text('Trang chủ giả'), findsOneWidget);
    });

    testWidgets('đặt xong bấm Xem đơn → Theo dõi đơn của đúng đơn đó; '
        'quay lại thì về Trang chủ', (tester) async {
      await openCheckout(tester);
      await confirm(tester);
      await tester.tap(find.byKey(const Key('view_order_button')));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Theo dõi đơn'), findsOneWidget);
      expect(
        tester.widget<SelectableText>(find.byKey(const Key('order_code'))).data,
        'CPG-0007',
      );
      expect(server.to('/orders/CPG-0007').single.method, 'GET');

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Trang chủ giả'), findsOneWidget);
    });

    testWidgets(
      'bấm Xác nhận liên tục: nút khóa trong lúc chờ, chỉ ra một đơn',
      (tester) async {
        await openCheckout(tester);
        server.hold = Completer<void>();
        for (var i = 0; i < 3; i++) {
          await tester.tap(
            find.byKey(const Key('confirm_button')),
            warnIfMissed: false,
          );
          await tester.pump();
        }
        expect(confirmEnabled(tester), isFalse);
        expect(
          tester
              .widget<TextField>(find.byKey(const Key('pickup_field')))
              .enabled,
          isFalse,
        );
        server.hold!.complete();
        server.hold = null;
        await tester.pumpAndSettle();

        expect(orderRequests().length, 1);
        expect(server.ordersByRequestId.length, 1);
        expect(find.byKey(const Key('order_code')), findsOneWidget);
      },
    );

    testWidgets('mất mạng: giữ chữ và giỏ, bấm lại gửi cùng request_id → '
        'vẫn một đơn', (tester) async {
      await openCheckout(tester);
      await type(tester, 'pickup_field', '10:45');
      await type(tester, 'note_field', 'ít đá');
      await tester.tap(await reveal(tester, 'payment_vietqr'));
      await tester.pump();

      server.offline = true;
      await confirm(tester);
      expect(find.text('Mất mạng, bấm lại để thử'), findsOneWidget);
      expect(fieldText(tester, 'pickup_field'), '10:45');
      expect(fieldText(tester, 'note_field'), 'ít đá');
      expect(cart.count, 3);
      expect(confirmEnabled(tester), isTrue);

      // Lần này server tạo đơn xong nhưng câu trả lời bị mất.
      server
        ..offline = false
        ..dropOrderResponse = true;
      await confirm(tester);
      expect(find.text('Mất mạng, bấm lại để thử'), findsOneWidget);
      expect(server.ordersByRequestId.length, 1);

      // Bấm lại: cùng request_id → server trả đúng đơn đã tạo, không ra đơn thứ hai.
      await confirm(tester);
      final ids = orderRequests().map((b) => b['request_id']).toSet();
      expect(orderRequests().length, 3);
      expect(ids.length, 1, reason: 'cùng giỏ → cùng request_id');
      expect(server.ordersByRequestId.length, 1);
      expect(find.byKey(const Key('order_code')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('order_vietqr'))).data,
        'Chuyển khoản ${vnd('93.000')} với nội dung CPG-0007 trước 08:15. '
        'Quá hạn đơn sẽ tự hủy.',
      );
    });

    testWidgets('lỗi server: giờ lấy → dưới ô giờ; món hết → kèm tên món; '
        'giỏ còn nguyên', (tester) async {
      await openCheckout(tester);
      server.nextOrderError = (
        400,
        'PICKUP_TIME_INVALID',
        'Giờ lấy phải sau bây giờ và trong giờ mở cửa 06:30 – 21:00.',
        null,
      );
      await confirm(tester);
      expect(
        find.text(
          'Giờ lấy phải sau bây giờ và trong giờ mở cửa 06:30 – 21:00.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('checkout_error')), findsNothing);

      server.unavailable = {19};
      await confirm(tester);
      expect(
        find.text(
          'Có món trong giỏ đã hết, bạn bỏ ra rồi đặt lại nhé. (Bánh tiramisu)',
        ),
        findsOneWidget,
      );
      expect(cart.items.length, 2);
      expect(find.byKey(const Key('order_code')), findsNothing);
    });

    testWidgets('mang mã giảm giá từ Giỏ hàng: tiền giảm do server tính, '
        'mã hết hạn lúc đặt báo dưới dòng mã', (tester) async {
      await openCheckout(tester, voucherCode: 'GIAM20K');
      expect(find.text('Mã giảm giá: GIAM20K'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('checkout_discount'))).data,
        '−${vnd('20.000')}',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('checkout_total'))).data,
        vnd('73.000'),
      );

      server.nextOrderError = (
        409,
        'VOUCHER_INVALID',
        'Mã giảm giá đã hết hạn hoặc chưa tới ngày dùng.',
        {'reason': 'expired'},
      );
      await confirm(tester);
      expect(orderRequests().single['voucher_code'], 'GIAM20K');
      expect(
        find.text('Mã giảm giá đã hết hạn hoặc chưa tới ngày dùng.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('checkout_voucher_remove')));
      await tester.pumpAndSettle();
      await confirm(tester);
      expect(orderRequests().last.containsKey('voucher_code'), isFalse);
      expect(
        orderRequests().first['request_id'],
        isNot(orderRequests().last['request_id']),
        reason: 'bỏ mã = giỏ khác → request_id mới',
      );
      expect(find.byKey(const Key('order_code')), findsOneWidget);
    });
  });
}
