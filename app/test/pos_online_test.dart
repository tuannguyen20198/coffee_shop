import 'dart:convert';

import 'package:caphe_go/api_client.dart';
import 'package:caphe_go/main_pos.dart';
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
    await tester.pumpWidget(TamBongApp(api: api));
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget); // huy hiệu đơn mới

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
}
