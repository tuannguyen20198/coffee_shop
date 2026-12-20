// Màn "Đơn của quán" (nhân viên): việc 24 lấy danh sách, việc 22 / 14 chuyển trạng thái kế tiếp.
import 'dart:async';
import 'dart:convert';

import 'package:caphe_go/api_client.dart';
import 'package:caphe_go/main.dart';
import 'package:caphe_go/screens/shop_orders_screen.dart';
import 'package:caphe_go/session.dart';
import 'package:caphe_go/shop_orders.dart';
import 'package:caphe_go/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Map<String, Object?> shopOrder(
  String code,
  String status, {
  String payment = 'not_required',
  String? note,
}) => {
  'order_code': code,
  'status': status,
  'payment_method': payment == 'not_required' ? 'cash' : 'vietqr',
  'payment_status': payment,
  'pickup_at': '2026-12-21T08:00:00+07:00',
  'items': [
    {
      'product_name': 'Cà phê muối',
      'options': [
        {'group': 'size', 'name': 'M'},
        {'group': 'ice', 'name': 'Ít đá'},
        {'group': 'sugar', 'name': 'Ít đường'},
      ],
      'quantity': 2,
    },
    {'product_name': 'Bánh tiramisu', 'options': [], 'quantity': 1},
  ],
  'note': note,
  'created_at': '2026-12-20T19:02:11+07:00',
};

/// Máy chủ giả cho màn này: giữ danh sách đơn, đổi trạng thái như server thật.
class FakeShopServer {
  FakeShopServer(this.orders);

  final List<Map<String, Object?>> orders;
  final List<http.Request> requests = [];
  bool offline = false;
  Completer<void>? hold;

  /// Lỗi trả cho lần bấm nút kế tiếp (rồi tự xóa): (HTTP, code, message).
  (int, String, String)? nextActionError;

  http.Response _json(int status, Object body) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  late final http.Client client = MockClient((request) async {
    requests.add(request);
    if (offline) throw http.ClientException('mất mạng');
    await hold?.future;
    final path = request.url.path.replaceFirst('/api/v1', '');
    if (request.method == 'GET' && path == '/staff/orders') {
      return _json(200, {'data': orders});
    }
    if (request.method == 'GET' && path == '/menu') {
      return _json(200, {'data': []});
    }
    final match = RegExp(r'^/orders/([^/]+)/(status|pickup)$').firstMatch(path);
    if (request.method == 'POST' && match != null) {
      final error = nextActionError;
      if (error != null) {
        nextActionError = null;
        return _json(error.$1, {
          'error': {'code': error.$2, 'message': error.$3},
        });
      }
      final order = orders.firstWhere((o) => o['order_code'] == match[1]);
      if (match[2] == 'pickup') {
        orders.remove(order);
        return _json(200, {
          'data': {...order, 'status': 'picked_up'},
        });
      }
      order['status'] = (jsonDecode(request.body) as Map)['status'];
      return _json(200, {'data': order});
    }
    return _json(404, {
      'error': {'code': 'NOT_FOUND', 'message': 'Không tìm thấy.'},
    });
  });

  ApiClient api() => ApiClient(
    httpClient: client,
    store: MemorySessionStore(sampleSession(role: 'staff')),
  );
}

Future<void> pumpScreen(
  WidgetTester tester,
  FakeShopServer server, {
  double textScale = 1.0,
}) async {
  usePhoneSize(tester);
  final api = server.api();
  await api.restoreSession();
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: ShopOrdersScreen(api: api),
    ),
  );
}

String statusOf(WidgetTester tester, String code) => tester
    .widget<Text>(
      find.descendant(
        of: find.byKey(Key('shop_status_$code')),
        matching: find.byType(Text),
      ),
    )
    .data!;

String actionLabel(WidgetTester tester, String code) => tester
    .widget<Text>(
      find.descendant(
        of: find.byKey(Key('shop_action_$code')),
        matching: find.byType(Text),
      ),
    )
    .data!;

void main() {
  test('bước kế tiếp theo đúng thứ tự trạng thái trong docs/api.md', () {
    ShopOrder of(String status, [String pay = 'not_required']) =>
        ShopOrder.fromJson(shopOrder('CPG-0001', status, payment: pay))!;
    expect(of('placed').nextAction, ShopAction.startPreparing);
    expect(of('preparing').nextAction, ShopAction.markReady);
    expect(of('ready').nextAction, ShopAction.handOver);
    expect(of('placed', 'unpaid').waitingPayment, isTrue);
    expect(of('placed', 'paid').waitingPayment, isFalse);
    expect(
      of('placed').items.first.label,
      'Cà phê muối · Size M · Ít đá · Ít đường × 2',
    );
    expect(of('placed').items.last.label, 'Bánh tiramisu × 1');
    expect(canSeeShopOrders('staff'), isTrue);
    expect(canSeeShopOrders('owner'), isTrue);
    expect(canSeeShopOrders('customer'), isFalse);
    expect(canSeeShopOrders(null), isFalse);
  });

  testWidgets('tab "Đơn quán" chỉ có ở tài khoản nhân viên', (tester) async {
    usePhoneSize(tester);
    for (final (role, tabs) in [('customer', 4), ('staff', 5)]) {
      final server = FakeShopServer([]);
      await tester.pumpWidget(
        CaPheGoApp(
          key: ValueKey(role),
          httpClient: server.client,
          sessionStore: MemorySessionStore(sampleSession(role: role)),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(NavigationDestination),
        findsNWidgets(tabs),
        reason: role,
      );
      expect(
        find.byKey(const Key('tab_shop_orders')),
        role == 'staff' ? findsOneWidget : findsNothing,
      );
      // Chưa mở tab thì chưa gọi việc 24.
      expect(
        server.requests.where((r) => r.url.path.endsWith('/staff/orders')),
        isEmpty,
      );
      if (role == 'staff') {
        await tester.tap(find.byKey(const Key('tab_shop_orders')));
        await tester.pumpAndSettle();
        expect(find.text(ShopOrdersScreen.title), findsOneWidget);
        expect(find.byKey(const Key('shop_orders_empty')), findsOneWidget);
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('đang tải → danh sách: mã đơn, món, trạng thái, nút kế tiếp', (
    tester,
  ) async {
    final server = FakeShopServer([
      shopOrder('CPG-0007', 'placed', note: 'Ít ngọt'),
      shopOrder('CPG-0008', 'preparing'),
      shopOrder('CPG-0009', 'ready'),
      shopOrder('CPG-0010', 'placed', payment: 'unpaid'),
    ])..hold = Completer<void>();
    await pumpScreen(tester, server);
    await tester.pump();
    expect(find.byKey(const Key('shop_orders_loading')), findsOneWidget);

    server.hold!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shop_orders_list')), findsOneWidget);
    expect(find.text('CPG-0007'), findsOneWidget);
    expect(
      find.text('Cà phê muối · Size M · Ít đá · Ít đường × 2'),
      findsWidgets,
    );
    expect(find.text('Ghi chú: Ít ngọt'), findsOneWidget);
    expect(statusOf(tester, 'CPG-0007'), 'Đã đặt');
    expect(actionLabel(tester, 'CPG-0007'), 'Bắt đầu pha');
    expect(statusOf(tester, 'CPG-0008'), 'Đang pha');
    expect(actionLabel(tester, 'CPG-0008'), 'Xong');

    await tester.scrollUntilVisible(
      find.byKey(const Key('shop_action_CPG-0010')),
      200,
    );
    expect(statusOf(tester, 'CPG-0009'), 'Xong');
    expect(actionLabel(tester, 'CPG-0009'), 'Đã giao');
    // Đơn VietQR chưa trả: nút khóa.
    expect(actionLabel(tester, 'CPG-0010'), 'Chưa chuyển khoản');
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('shop_action_CPG-0010')))
          .onPressed,
      isNull,
    );
    expect(find.byKey(const Key('shop_unpaid_CPG-0010')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bấm nút: gọi việc 22 rồi việc 14, cập nhật đúng dòng đó', (
    tester,
  ) async {
    final server = FakeShopServer([
      shopOrder('CPG-0007', 'placed'),
      shopOrder('CPG-0008', 'placed'),
    ]);
    await pumpScreen(tester, server);
    await tester.pumpAndSettle();

    // Giữ câu trả lời: nút đang chờ bị khóa, bấm lại không gửi thêm.
    server.hold = Completer<void>();
    await tester.tap(find.byKey(const Key('shop_action_CPG-0007')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('shop_action_CPG-0007')));
    server.hold!.complete();
    server.hold = null;
    await tester.pumpAndSettle();
    final posts = server.requests.where((r) => r.method == 'POST').toList();
    expect(posts, hasLength(1));
    expect(posts.single.url.path, '/api/v1/orders/CPG-0007/status');
    expect(jsonDecode(posts.single.body), {'status': 'preparing'});
    expect(statusOf(tester, 'CPG-0007'), 'Đang pha');
    expect(actionLabel(tester, 'CPG-0007'), 'Xong');
    expect(
      statusOf(tester, 'CPG-0008'),
      'Đã đặt',
      reason: 'dòng khác không đổi',
    );

    await tester.tap(find.byKey(const Key('shop_action_CPG-0007')));
    await tester.pumpAndSettle();
    expect(statusOf(tester, 'CPG-0007'), 'Xong');
    expect(jsonDecode(server.requests.last.body), {'status': 'ready'});

    await tester.tap(find.byKey(const Key('shop_action_CPG-0007')));
    await tester.pumpAndSettle();
    expect(server.requests.last.url.path, '/api/v1/orders/CPG-0007/pickup');
    expect(find.byKey(const Key('shop_order_CPG-0007')), findsNothing);
    expect(find.text('Đã giao CPG-0007'), findsOneWidget);
    expect(find.byKey(const Key('shop_order_CPG-0008')), findsOneWidget);
  });

  testWidgets(
    'server từ chối (người khác vừa đổi): báo câu của server, tải lại',
    (tester) async {
      final server = FakeShopServer([shopOrder('CPG-0007', 'placed')]);
      await pumpScreen(tester, server);
      await tester.pumpAndSettle();

      server.orders.first['status'] =
          'preparing'; // nhân viên khác đã bấm trước
      server.nextActionError = (
        409,
        'STATUS_TRANSITION_INVALID',
        'Đơn đang "đang pha", không chuyển sang "đang pha" được.',
      );
      await tester.tap(find.byKey(const Key('shop_action_CPG-0007')));
      await tester.pumpAndSettle();
      expect(
        find.text('Đơn đang "đang pha", không chuyển sang "đang pha" được.'),
        findsOneWidget,
      );
      expect(statusOf(tester, 'CPG-0007'), 'Đang pha');
      expect(
        server.requests.where((r) => r.url.path.endsWith('/staff/orders')),
        hasLength(2),
      );
    },
  );

  testWidgets('mất mạng: báo lỗi + Thử lại; trống: "Chưa có đơn nào cần làm"', (
    tester,
  ) async {
    final server = FakeShopServer([])..offline = true;
    await pumpScreen(tester, server);
    await tester.pumpAndSettle();
    expect(find.text('Mất mạng'), findsOneWidget);

    server.offline = false;
    await tester.tap(find.byKey(const Key('error_retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shop_orders_empty')), findsOneWidget);
    expect(find.text('Chưa có đơn nào cần làm'), findsOneWidget);

    // Có đơn mới: bấm Tải lại thì hiện.
    server.orders.add(shopOrder('CPG-0011', 'placed'));
    await tester.tap(find.byKey(const Key('shop_orders_reload')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shop_order_CPG-0011')), findsOneWidget);

    // Bấm nút lúc mất mạng: báo, dòng giữ nguyên.
    server.offline = true;
    await tester.tap(find.byKey(const Key('shop_action_CPG-0011')));
    await tester.pumpAndSettle();
    expect(find.text('Mất mạng, thử lại'), findsOneWidget);
    expect(statusOf(tester, 'CPG-0011'), 'Đã đặt');
  });

  testWidgets('màn 360 px, chữ 1.3: không tràn', (tester) async {
    final server = FakeShopServer([
      shopOrder('CPG-0007', 'placed', note: 'Ít ngọt, mang đi giúp em nhé'),
      shopOrder('CPG-0010', 'placed', payment: 'unpaid'),
    ]);
    await pumpScreen(tester, server, textScale: 1.3);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shop_orders_list')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
