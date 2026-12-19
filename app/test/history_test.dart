// Tab Lịch sử: việc 10 (chia trang), mở lại đơn (việc 11), Đặt lại đơn cũ (UC08) với máy chủ giả.
import 'package:caphe_go/history.dart';
import 'package:caphe_go/main.dart';
import 'package:caphe_go/menu.dart';
import 'package:caphe_go/order.dart';
import 'package:caphe_go/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

String vnd(String digits) => '$digits\u00A0đ';

List<MenuCategory> sampleMenuCategories() => [
  for (final c in sampleMenu())
    MenuCategory(
      id: c['id']! as int,
      name: c['name']! as String,
      products: [
        for (final p in c['products']! as List) MenuProduct.fromJson(p)!,
      ],
    ),
];

void main() {
  group('Hàm thuần', () {
    test('đọc một đơn trong lịch sử; giờ đặt theo giờ Việt Nam', () {
      final o = OrderSummary.fromJson({
        'order_code': 'CPG-0007',
        'status': 'ready',
        'payment_status': 'not_required',
        'pickup_at': '2026-12-19T08:30:00+07:00',
        'total': 85000,
        'item_count': 3,
        'created_at': '2026-12-19T07:55:00+07:00',
      })!;
      expect(o.status, OrderStatus.ready);
      expect(o.itemCount, 3);
      expect(vnDateTime(o.createdAt), '19/12/2026 07:55');
      expect(OrderSummary.fromJson({'order_code': 'x'}), isNull);
    });

    test('Đặt lại: giữ đúng size/đá/đường; món hết hoặc tùy chọn cũ không còn '
        'thì không bỏ vào, báo tên', () {
      final lines = [
        for (final i in [
          orderItem(
            2,
            'Cà phê sữa đá',
            options: {'size': 'L', 'ice': 'Ít đá', 'sugar': 'Ít đường'},
            quantity: 2,
          ),
          orderItem(
            7,
            'Trà vải',
            options: {'size': 'M'},
          ), // tạm ẩn: không có ở việc 7
          orderItem(
            3,
            'Bạc xỉu',
            options: {'size': 'M', 'ice': 'Đá xay', 'sugar': 'Ít đường'},
          ), // "Đá xay" không còn
          orderItem(
            3,
            'Bạc xỉu',
            options: {'size': 'L'},
          ), // nhóm mới → mặc định
          orderItem(19, 'Bánh tiramisu', quantity: 3),
        ])
          OrderLine.fromJson(i)!,
      ];
      final plan = planReorder(lines, sampleMenuCategories());

      expect(plan.unavailable, ['Trà vải', 'Bạc xỉu']);
      expect(plan.lines.length, 3);
      final coffee = plan.lines[0];
      expect(coffee.product.id, 2);
      expect(
        [for (final g in OptionGroup.values) coffee.options[g]?.id],
        [29, 26, 31],
      );
      expect(coffee.quantity, 2);
      expect(
        [for (final g in OptionGroup.values) plan.lines[1].options[g]?.id],
        [29, 27, 32],
        reason: 'đá, đường lấy mức mặc định',
      );
      expect(plan.lines[2].options, isEmpty);
      expect(plan.lines[2].quantity, 3);
    });
  });

  group('Tab Lịch sử', () {
    late FakeAuthServer server;

    Future<void> openApp(
      WidgetTester tester, {
      List<Map<String, Object?>> orders = const [],
    }) async {
      usePhoneSize(tester);
      server = FakeAuthServer()..accept(sampleSession());
      for (final o in orders) {
        server.ordersByCode[o['order_code']! as String] = o;
      }
      await tester.pumpWidget(
        CaPheGoApp(
          httpClient: server.client,
          sessionStore: MemorySessionStore(sampleSession()),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> openTab(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('tab_history')));
      await tester.pumpAndSettle();
    }

    Iterable<String> historyQueries() => server.requests
        .where((r) => r.method == 'GET' && r.url.path == '/api/v1/orders')
        .map((r) => r.url.query);

    String textOf(WidgetTester tester, String key) =>
        tester.widget<Text>(find.byKey(Key(key))).data!;

    testWidgets('chỉ tải khi mở tab; mỗi đơn có ngày giờ đặt, mã, số món, '
        'tổng tiền, trạng thái', (tester) async {
      await openApp(
        tester,
        orders: [
          sampleOrder(code: 'CPG-0006', status: 'picked_up'),
          sampleOrder(
            code: 'CPG-0007',
            status: 'cancelled',
            cancelReason: 'customer',
            createdAt: '2026-12-19T09:10:00+07:00',
          ),
        ],
      );
      expect(historyQueries(), isEmpty, reason: 'tab chưa mở thì chưa gọi');

      await openTab(tester);
      expect(historyQueries(), ['page=1&per_page=20']);
      expect(find.widgetWithText(AppBar, 'Lịch sử'), findsOneWidget);

      // Mới nhất trước.
      final first = tester.getTopLeft(
        find.byKey(const Key('history_CPG-0007')),
      );
      final second = tester.getTopLeft(
        find.byKey(const Key('history_CPG-0006')),
      );
      expect(first.dy, lessThan(second.dy));

      expect(
        textOf(tester, 'history_meta_CPG-0007'),
        '19/12/2026 09:10 · 3 món',
      );
      expect(textOf(tester, 'history_total_CPG-0007'), vnd('85.000'));
      expect(
        find.descendant(
          of: find.byKey(const Key('history_status_CPG-0007')),
          matching: find.text('Đã hủy'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('history_status_CPG-0006')),
          matching: find.text('Đã nhận'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'chưa có đơn: "Chưa có đơn nào", Xem thực đơn về tab Trang chủ',
      (tester) async {
        await openApp(tester);
        await openTab(tester);
        expect(find.text('Chưa có đơn nào'), findsOneWidget);
        await tester.tap(find.text('Xem thực đơn'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('menu_grid')), findsOneWidget);
      },
    );

    testWidgets('mất mạng: báo Mất mạng + Thử lại', (tester) async {
      await openApp(tester, orders: [sampleOrder()]);
      server.offline = true;
      await openTab(tester);
      expect(find.text('Mất mạng'), findsOneWidget);

      server.offline = false;
      await tester.tap(find.byKey(const Key('error_retry')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('history_CPG-0007')), findsOneWidget);
    });

    testWidgets('mở lại tab thì tải lại: thấy đơn vừa đặt', (tester) async {
      await openApp(tester, orders: [sampleOrder(code: 'CPG-0006')]);
      await openTab(tester);
      expect(find.byKey(const Key('history_CPG-0008')), findsNothing);

      await tester.tap(find.byKey(const Key('tab_home')));
      await tester.pumpAndSettle();
      server.ordersByCode['CPG-0008'] = sampleOrder(code: 'CPG-0008');
      await openTab(tester);
      expect(historyQueries().length, 2);
      expect(find.byKey(const Key('history_CPG-0008')), findsOneWidget);
    });

    testWidgets('chia trang: cuộn gần cuối thì tải trang sau, không lặp đơn', (
      tester,
    ) async {
      await openApp(
        tester,
        orders: [
          for (var i = 1; i <= 25; i++)
            sampleOrder(code: 'CPG-${i.toString().padLeft(4, '0')}'),
        ],
      );
      await openTab(tester);
      expect(historyQueries(), ['page=1&per_page=20']);

      final oldest = find.byKey(const Key('history_CPG-0001'));
      await tester.scrollUntilVisible(
        oldest,
        300,
        scrollable: find.descendant(
          of: find.byKey(const Key('history_list')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      expect(historyQueries(), ['page=1&per_page=20', 'page=2&per_page=20']);
      expect(oldest, findsOneWidget);
      expect(find.byKey(const Key('history_more_loading')), findsNothing);
    });

    testWidgets(
      'chạm một đơn → Theo dõi đơn; hủy ở đó rồi quay về thì danh sách '
      'đã cập nhật',
      (tester) async {
        await openApp(tester, orders: [sampleOrder()]);
        await openTab(tester);
        await tester.tap(find.byKey(const Key('history_CPG-0007')));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(AppBar, 'Theo dõi đơn'), findsOneWidget);

        await tester.tap(find.byKey(const Key('cancel_order_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('cancel_dialog_yes')));
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const Key('history_status_CPG-0007')),
            matching: find.text('Đã hủy'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Đặt lại: món còn bán vào giỏ đúng size/đá/đường/số lượng, mở Giỏ hàng; '
      'món hết thì báo tên',
      (tester) async {
        await openApp(
          tester,
          orders: [
            sampleOrder(
              items: [
                orderItem(
                  2,
                  'Cà phê sữa đá',
                  options: {'size': 'L', 'ice': 'Ít đá', 'sugar': 'Ít đường'},
                  quantity: 2,
                ),
                orderItem(7, 'Trà vải', options: {'size': 'M'}),
              ],
            ),
          ],
        );
        await openTab(tester);
        await tester.tap(find.byKey(const Key('reorder_CPG-0007')));
        await tester.pumpAndSettle();

        expect(
          find.text('Không còn bán: Trà vải. Các món khác đã vào giỏ.'),
          findsOneWidget,
        );
        expect(find.widgetWithText(AppBar, 'Giỏ hàng'), findsOneWidget);
        expect(find.text('Cà phê sữa đá'), findsOneWidget);
        expect(find.text('Size L · Ít đá · Ít đường'), findsOneWidget);
        expect(find.text('Trà vải'), findsNothing);
        expect(
          tester
              .widget<Text>(
                find.descendant(
                  of: find.byKey(const Key('cart_line_0')),
                  matching: find.byKey(const Key('qty_value')),
                ),
              )
              .data,
          '2',
        );
        // Giá mới do server tính (39.000 × 2), không lấy giá đơn cũ; không tự dùng lại mã giảm giá.
        expect(textOf(tester, 'cart_total'), vnd('78.000'));
        expect(find.byKey(const Key('cart_voucher_discount')), findsNothing);
      },
    );

    testWidgets('Đặt lại khi mọi món đã hết: báo, ở lại Lịch sử, giỏ trống', (
      tester,
    ) async {
      await openApp(
        tester,
        orders: [
          sampleOrder(items: [orderItem(7, 'Trà vải')]),
        ],
      );
      await openTab(tester);
      await tester.tap(find.byKey(const Key('reorder_CPG-0007')));
      await tester.pumpAndSettle();
      expect(
        find.text('Các món của đơn này không còn bán: Trà vải'),
        findsOneWidget,
      );
      expect(find.widgetWithText(AppBar, 'Lịch sử'), findsOneWidget);
      expect(find.byKey(const Key('cart_count')), findsNothing);
    });

    testWidgets('Đặt lại lúc mất mạng: báo mất mạng, giỏ không đổi', (
      tester,
    ) async {
      await openApp(tester, orders: [sampleOrder()]);
      await openTab(tester);
      server.offline = true;
      await tester.tap(find.byKey(const Key('reorder_CPG-0007')));
      await tester.pumpAndSettle();
      expect(find.text('Mất mạng, thử lại'), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Lịch sử'), findsOneWidget);
    });

    testWidgets('chế độ tối, chữ phóng to 1.3: thẻ đơn không tràn', (
      tester,
    ) async {
      usePhoneSize(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      server = FakeAuthServer()..accept(sampleSession());
      server.ordersByCode['CPG-0007'] = sampleOrder(status: 'preparing');
      await tester.pumpWidget(
        CaPheGoApp(
          httpClient: server.client,
          sessionStore: MemorySessionStore(sampleSession()),
          themeMode: ThemeMode.dark,
        ),
      );
      await tester.pumpAndSettle();
      await openTab(tester);
      expect(find.byKey(const Key('history_CPG-0007')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
