import 'dart:convert';

import 'package:caphe_go/api_client.dart';
import 'package:caphe_go/main_pos.dart';
import 'package:caphe_go/pos/chime.dart';
import 'package:caphe_go/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

http.Response _json(Object data) => http.Response(
  jsonEncode({'data': data}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  testWidgets('nhân viên thấy số đơn mới, nhận đơn rồi thu tiền', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var progress = 'new';
    final posts = <String>[];
    final api = ApiClient(
      store: MemorySessionStore(
        Session(
          accessToken: 'a',
          accessExpiresAt: DateTime.now().add(const Duration(hours: 1)),
          refreshToken: 'r',
          user: const SessionUser(
            id: 1,
            email: 'nv@example.com',
            role: 'staff',
          ),
        ),
      ),
      httpClient: MockClient((request) async {
        final path = request.url.path.split('/api/v1').last;
        if (path == '/pos/menu') {
          return _json({'categories': [], 'products': [], 'toppings': []});
        }
        if (request.method == 'POST') {
          posts.add('$path ${request.body}');
          if (path.endsWith('/advance')) progress = 'preparing';
          return _json({});
        }
        return _json([
          {
            'order_code': 'TTB-261226-001',
            'total': 37000,
            'progress': progress,
            'pickup_at': '2026-12-26T11:30:00+07:00',
            'customer_name': 'Lan',
            'customer_phone': '0901234567',
            'items': [],
          },
        ]);
      }),
    );
    var rings = 0;
    final original = playChime;
    playChime = () => rings++;
    addTearDown(() => playChime = original);
    await tester.pumpWidget(TamBongApp(api: api));
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget); // huy hiệu đơn mới
    expect(rings, 1);

    await tester.tap(find.byKey(const Key('pos_online')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cash_TTB-261226-001')), findsNothing);
    await tester.tap(find.byKey(const Key('prepare_TTB-261226-001')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cash_TTB-261226-001')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('collect_confirm')));
    await tester.pumpAndSettle();

    expect(posts, [
      '/pos/online-orders/TTB-261226-001/advance {"progress":"preparing"}',
      '/pos/online-orders/TTB-261226-001/collect {"payment_method":"cash"}',
    ]);
  });

  testWidgets('đơn giao: hiện địa chỉ và bấm Đang giao', (tester) async {
    final posts = <String>[];
    final api = ApiClient(
      store: MemorySessionStore(
        Session(
          accessToken: 'a',
          accessExpiresAt: DateTime.now().add(const Duration(hours: 1)),
          refreshToken: 'r',
          user: const SessionUser(id: 1, email: 'x@x.vn', role: 'staff'),
        ),
      ),
      httpClient: MockClient((request) async {
        final path = request.url.path.split('/api/v1').last;
        if (request.method == 'POST') posts.add('$path ${request.body}');
        final data = path == '/pos/menu'
            ? {'categories': [], 'products': [], 'toppings': []}
            : [
                {
                  'order_code': 'TTB-261226-002',
                  'progress': 'ready',
                  'total': 70000,
                  'pickup_at': '2026-12-26T11:30:00+07:00',
                  'customer_name': 'Lan',
                  'customer_phone': '0901234567',
                  'delivery_address': '12 Lê Lợi',
                  'delivery_fee': 10000,
                  'items': [],
                },
              ];
        return http.Response(
          jsonEncode({'data': data}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    await tester.pumpWidget(TamBongApp(api: api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_online')));
    await tester.pumpAndSettle();
    expect(find.textContaining('12 Lê Lợi'), findsOneWidget);
    await tester.tap(find.byKey(const Key('deliver_TTB-261226-002')));
    await tester.pumpAndSettle();
    expect(posts, [
      '/pos/online-orders/TTB-261226-002/advance {"progress":"delivering"}',
    ]);
  });

  testWidgets('server báo là reo ngay, không đợi tới lượt hỏi', (tester) async {
    var orders = <Map<String, dynamic>>[];
    var rings = 0;
    final original = playChime;
    playChime = () => rings++;
    addTearDown(() => playChime = original);
    void Function()? message;
    final sent = <String>[];
    var closed = false;
    final api = ApiClient(
      store: MemorySessionStore(
        Session(
          accessToken: 've-cua-quay',
          accessExpiresAt: DateTime.now().add(const Duration(hours: 1)),
          refreshToken: 'r',
          user: const SessionUser(id: 1, email: 'x@x.vn', role: 'staff'),
        ),
      ),
      httpClient: MockClient((request) async {
        final path = request.url.path.split('/api/v1').last;
        return http.Response(
          jsonEncode({
            'data': path == '/pos/menu'
                ? {'categories': [], 'products': [], 'toppings': []}
                : path == '/pos/table-requests'
                ? []
                : orders,
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    await tester.pumpWidget(
      TamBongApp(
        api: api,
        live: (url, token, {required onMessage, required onClose}) {
          sent.add('${url.scheme} ${url.path.split('/api/v1').last} $token');
          message = onMessage;
          return () => closed = true;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(sent, ['ws /pos/live ve-cua-quay']);
    expect(rings, 0);

    orders = [
      {'order_code': 'TTB-261226-007', 'progress': 'new'},
    ];
    message!();
    await tester.pumpAndSettle(); // chưa tới 15 giây
    expect(rings, 1);
    expect(find.text('Có đơn online mới'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    expect(closed, isTrue);
  });
}
