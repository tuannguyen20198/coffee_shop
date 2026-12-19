// Theo dõi đơn: xem một đơn (việc 11), hủy đơn (việc 12) với máy chủ giả.
import 'dart:async';

import 'package:caphe_go/api_client.dart';
import 'package:caphe_go/order.dart';
import 'package:caphe_go/screens/order_tracking_screen.dart';
import 'package:caphe_go/session.dart';
import 'package:caphe_go/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

String vnd(String digits) => '$digits\u00A0đ';

/// 01:00 UTC = 08:00 giờ Việt Nam ngày 19/12/2026.
final fixedNow = DateTime.utc(2026, 12, 19, 1, 0);

void main() {
  group('Đọc đơn (hàm thuần)', () {
    test('đơn mẫu: món kèm size/đá/đường, tiền và cách trả do server trả', () {
      final o = OrderDetail.fromJson(sampleOrder())!;
      expect(o.orderCode, 'CPG-0007');
      expect(o.status, OrderStatus.placed);
      expect(o.items.first.optionsLabel, 'Size M · Ít đá · Ít đường');
      expect(o.items.last.optionsLabel, '');
      expect(o.total, 85000);
      expect(o.canCancel, isTrue);
      expect(o.paidLabel, 'Trả khi tới quầy');
      expect(o.awaitingTransfer, isFalse);
      expect(o.cancelMessage, isNull);
    });

    test(
      'trạng thái: chỉ hủy được khi Đã đặt; lý do hủy thành câu tiếng Việt',
      () {
        OrderDetail order(String status, [String? reason]) =>
            OrderDetail.fromJson(
              sampleOrder(status: status, cancelReason: reason),
            )!;
        expect(order('preparing').canCancel, isFalse);
        expect(order('ready').canCancel, isFalse);
        expect(order('picked_up').status, OrderStatus.pickedUp);
        expect(
          order('cancelled', 'customer').cancelMessage,
          'Bạn đã hủy đơn này',
        );
        expect(
          order('cancelled', 'payment_timeout').cancelMessage,
          'Đơn đã hủy vì quá 15 phút chưa chuyển khoản',
        );
        expect(order('cancelled').cancelMessage, 'Đơn đã hủy');
        expect(OrderDetail.fromJson(sampleOrder(status: 'la')), isNull);
      },
    );

    test('VietQR: chưa trả thì chờ chuyển khoản; đã trả thì không', () {
      final unpaid = OrderDetail.fromJson(
        sampleOrder(
          paymentMethod: 'vietqr',
          paymentDeadline: '2026-12-19T08:15:00+07:00',
        ),
      )!;
      expect(unpaid.awaitingTransfer, isTrue);
      expect(unpaid.paidLabel, 'Chưa trả');
      final paid = OrderDetail.fromJson(
        sampleOrder(
          paymentMethod: 'vietqr',
          paidAt: '2026-12-19T08:01:00+07:00',
        ),
      )!;
      expect(paid.awaitingTransfer, isFalse);
      expect(paid.paidLabel, 'Đã trả');
    });

    test(
      'giờ hiện theo giờ Việt Nam; khác ngày thì kèm ngày; đếm ngược mm:ss',
      () {
        final t = DateTime.parse('2026-12-19T08:30:00+07:00');
        expect(vnPickupLabel(t, fixedNow), '08:30');
        expect(
          vnPickupLabel(DateTime.parse('2026-12-20T07:00:00+07:00'), fixedNow),
          '07:00, 20/12',
        );
        expect(
          countdownLabel(const Duration(minutes: 12, seconds: 5)),
          '12:05',
        );
        expect(countdownLabel(const Duration(seconds: -3)), '00:00');
      },
    );
  });

  group('Màn Theo dõi đơn', () {
    late FakeAuthServer server;
    late DateTime clock;
    final navigator = GlobalKey<NavigatorState>();

    Future<void> openOrder(
      WidgetTester tester, {
      Map<String, Object?>? order,
      String code = 'CPG-0007',
      bool settle = true,
      double textScale = 1,
      Brightness brightness = Brightness.light,
    }) async {
      usePhoneSize(tester);
      clock = fixedNow;
      server = FakeAuthServer()..accept(sampleSession());
      if (order != null) {
        server.ordersByCode[order['order_code']! as String] = order;
      }
      final api = ApiClient(
        httpClient: server.client,
        store: MemorySessionStore(sampleSession()),
      );
      await api.restoreSession();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          theme: buildAppTheme(brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const Scaffold(body: Text('Trang chủ giả')),
        ),
      );
      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => OrderTrackingScreen(
              api: api,
              orderCode: code,
              now: () => clock,
            ),
          ),
        ),
      );
      if (settle) await tester.pumpAndSettle();
    }

    String textOf(WidgetTester tester, String key) {
      final w = tester.widget(find.byKey(Key(key)));
      return w is SelectableText ? w.data! : (w as Text).data!;
    }

    Chip chip(WidgetTester tester, String code) =>
        tester.widget<Chip>(find.byKey(Key('status_$code')));

    Iterable<String> cancelCalls() => server
        .to('/cancel')
        .where((r) => r.method == 'POST')
        .map((r) => r.url.path);

    Future<void> reveal(WidgetTester tester, String key) async {
      await tester.scrollUntilVisible(
        find.byKey(Key(key)),
        100,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('order_body')),
              matching: find.byType(Scrollable),
            )
            .first, // mã đơn (SelectableText) cũng có Scrollable bên trong
      );
    }

    Future<void> cancelAndConfirm(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('cancel_order_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cancel_dialog_yes')));
      await tester.pumpAndSettle();
    }

    testWidgets('đơn đang pha: mã đơn, trạng thái, giờ lấy, món, tiền, '
        'cách trả; không có nút Hủy', (tester) async {
      await openOrder(tester, order: sampleOrder(status: 'preparing'));
      expect(find.widgetWithText(AppBar, 'Theo dõi đơn'), findsOneWidget);
      expect(textOf(tester, 'order_code'), 'CPG-0007');
      expect(server.to('/orders/CPG-0007').single.method, 'GET');

      expect(chip(tester, 'placed').avatar, isNotNull, reason: 'đã qua');
      expect(chip(tester, 'preparing').backgroundColor, isNotNull);
      expect(chip(tester, 'ready').backgroundColor, isNull);
      expect(chip(tester, 'ready').avatar, isNull);
      expect(find.byKey(const Key('status_cancelled')), findsNothing);

      expect(textOf(tester, 'order_pickup'), '08:30');
      expect(
        find.text('Cà phê muối · Size M · Ít đá · Ít đường × 2'),
        findsOneWidget,
      );
      expect(find.text('Bánh tiramisu × 1'), findsOneWidget);
      await reveal(tester, 'order_paid');
      expect(textOf(tester, 'order_subtotal'), vnd('105.000'));
      expect(textOf(tester, 'order_discount'), '−${vnd('20.000')}');
      expect(find.text('Giảm giá (GIAM20K)'), findsOneWidget);
      expect(textOf(tester, 'order_total'), vnd('85.000'));
      expect(find.text('Tiền mặt tại quầy'), findsOneWidget);
      expect(textOf(tester, 'order_paid'), 'Trả khi tới quầy');
      expect(find.byKey(const Key('order_transfer')), findsNothing);
      expect(find.byKey(const Key('cancel_order_button')), findsNothing);
    });

    testWidgets(
      'Hủy đơn: hỏi lại; "Không" thì không gửi; đồng ý thì đơn thành Đã hủy',
      (tester) async {
        await openOrder(tester, order: sampleOrder());
        await tester.tap(find.byKey(const Key('cancel_order_button')));
        await tester.pumpAndSettle();
        expect(find.text('Hủy đơn CPG-0007?'), findsOneWidget);
        await tester.tap(find.byKey(const Key('cancel_dialog_no')));
        await tester.pumpAndSettle();
        expect(cancelCalls(), isEmpty);
        expect(chip(tester, 'placed').backgroundColor, isNotNull);

        await cancelAndConfirm(tester);
        expect(cancelCalls(), ['/api/v1/orders/CPG-0007/cancel']);
        expect(find.byKey(const Key('status_cancelled')), findsOneWidget);
        expect(find.byKey(const Key('status_placed')), findsNothing);
        expect(textOf(tester, 'order_cancel_message'), 'Bạn đã hủy đơn này');
        expect(find.byKey(const Key('cancel_order_button')), findsNothing);
      },
    );

    testWidgets(
      'quán vừa bắt đầu pha: báo câu của server, tải lại thấy Đang pha',
      (tester) async {
        await openOrder(tester, order: sampleOrder());
        server.ordersByCode['CPG-0007']!['status'] = 'preparing';
        await cancelAndConfirm(tester);
        expect(
          textOf(tester, 'cancel_error'),
          'Quán đã bắt đầu pha, không hủy được nữa.',
        );
        expect(chip(tester, 'preparing').backgroundColor, isNotNull);
        expect(find.byKey(const Key('cancel_order_button')), findsNothing);
      },
    );

    testWidgets('hủy lúc mất mạng: báo mất mạng, đơn như cũ; nút khóa khi chờ; '
        'bấm lại thì hủy được', (tester) async {
      await openOrder(tester, order: sampleOrder());
      server.offline = true;
      await cancelAndConfirm(tester);
      expect(textOf(tester, 'cancel_error'), 'Mất mạng, bấm lại để thử');
      expect(chip(tester, 'placed').backgroundColor, isNotNull);

      server
        ..offline = false
        ..hold = Completer<void>();
      await tester.tap(find.byKey(const Key('cancel_order_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cancel_dialog_yes')));
      await tester.pump();
      await tester.pump();
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('cancel_order_button')),
            )
            .onPressed,
        isNull,
        reason: 'khóa nút trong lúc chờ',
      );
      server.hold!.complete();
      server.hold = null;
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('status_cancelled')), findsOneWidget);
      expect(find.byKey(const Key('cancel_error')), findsNothing);
    });

    testWidgets('VietQR chưa trả: nội dung chuyển khoản, đếm ngược tới hạn, '
        'quá hạn thì nhắc Tải lại', (tester) async {
      await openOrder(
        tester,
        order: sampleOrder(
          paymentMethod: 'vietqr',
          paymentDeadline: '2026-12-19T08:12:05+07:00',
        ),
      );
      await reveal(tester, 'order_countdown');
      expect(textOf(tester, 'order_paid'), 'Chưa trả');
      expect(
        find.text(
          'Chuyển khoản ${vnd('85.000')} với nội dung CPG-0007. Quá hạn đơn sẽ tự hủy.',
        ),
        findsOneWidget,
      );
      expect(textOf(tester, 'order_countdown'), '12:05');

      clock = clock.add(const Duration(minutes: 2, seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(textOf(tester, 'order_countdown'), '10:04');

      clock = clock.add(const Duration(minutes: 11));
      await tester.pump(const Duration(seconds: 1));
      expect(
        textOf(tester, 'order_countdown'),
        'Đã quá hạn chuyển khoản, bấm Tải lại để xem trạng thái mới',
      );
    });

    testWidgets(
      'đơn tự hủy vì quá 15 phút (UC14): ghi rõ lý do, không có nút Hủy',
      (tester) async {
        await openOrder(
          tester,
          order: sampleOrder(
            status: 'cancelled',
            paymentMethod: 'vietqr',
            paymentDeadline: '2026-12-19T07:50:00+07:00',
            cancelReason: 'payment_timeout',
          ),
        );
        expect(find.byKey(const Key('status_cancelled')), findsOneWidget);
        expect(
          textOf(tester, 'order_cancel_message'),
          'Đơn đã hủy vì quá 15 phút chưa chuyển khoản',
        );
        expect(find.byKey(const Key('order_transfer')), findsNothing);
        expect(find.byKey(const Key('cancel_order_button')), findsNothing);
      },
    );

    testWidgets('đơn không có (hoặc của người khác): câu của server', (
      tester,
    ) async {
      await openOrder(tester, code: 'CPG-9999');
      expect(find.byKey(const Key('order_not_found')), findsOneWidget);
      expect(find.text('Không tìm thấy đơn này.'), findsOneWidget);
    });

    testWidgets('tải lần đầu lúc mất mạng: báo Mất mạng + Thử lại', (
      tester,
    ) async {
      await openOrder(tester, order: sampleOrder(), settle: false);
      server.offline = true;
      await tester.pumpAndSettle();
      expect(find.text('Mất mạng'), findsOneWidget);

      server.offline = false;
      await tester.tap(find.byKey(const Key('error_retry')));
      await tester.pumpAndSettle();
      expect(textOf(tester, 'order_code'), 'CPG-0007');
    });

    testWidgets('Tải lại: thấy trạng thái mới; mất mạng thì giữ trạng thái cũ, '
        'ghi giờ lần tải được', (tester) async {
      await openOrder(tester, order: sampleOrder());
      server.ordersByCode['CPG-0007']!['status'] = 'ready';
      clock = clock.add(const Duration(minutes: 5));
      await tester.tap(find.byKey(const Key('order_refresh')));
      await tester.pumpAndSettle();
      expect(chip(tester, 'ready').backgroundColor, isNotNull);
      expect(find.byKey(const Key('cancel_order_button')), findsNothing);

      server.offline = true;
      clock = clock.add(const Duration(minutes: 5));
      await tester.tap(find.byKey(const Key('order_refresh')));
      await tester.pumpAndSettle();
      expect(
        find.text('Mất mạng — đang hiện trạng thái lúc 08:05'),
        findsOneWidget,
      );
      expect(chip(tester, 'ready').backgroundColor, isNotNull);

      server.offline = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('order_stale')), findsNothing);
    });

    testWidgets('chế độ tối, chữ phóng to 1.3: màn không tràn', (tester) async {
      await openOrder(
        tester,
        order: sampleOrder(
          paymentMethod: 'vietqr',
          paymentDeadline: '2026-12-19T08:15:00+07:00',
          pointsUsed: 5,
          note: 'ít ngọt giúp em',
        ),
        textScale: 1.3,
        brightness: Brightness.dark,
      );
      await reveal(tester, 'order_points');
      expect(textOf(tester, 'order_points'), '−${vnd('5.000')}');
      await reveal(tester, 'order_note');
      expect(tester.takeException(), isNull);
    });
  });
}
