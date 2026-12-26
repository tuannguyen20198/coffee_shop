import 'dart:convert';

import 'package:caphe_go/api_client.dart';
import 'package:caphe_go/main_pos.dart';
import 'package:caphe_go/models.dart';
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
  testWidgets('mở bàn, gọi món, đánh dấu đã ra, thu tiền mặt', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Map<String, dynamic>? order;
    final writes = <String>[];
    Map<String, dynamic> line(bool served) => {
      'id': 7,
      'product_name': 'Cơm sườn',
      'quantity': 1,
      'line_total': 30000,
      'toppings': [],
      'served': served,
    };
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
          return _json({
            'categories': [],
            'products': [
              {
                'id': '5',
                'category_id': '1',
                'name': 'Cơm sườn',
                'price': 30000,
              },
            ],
            'toppings': [],
          });
        }
        if (request.method == 'GET') {
          return _json(
            path == '/pos/tables'
                ? [
                    {
                      'id': '1',
                      'name': 'Bàn 1',
                      'is_hidden': false,
                      'order': order,
                    },
                  ]
                : [],
          );
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        writes.add('${request.method} $path ${body.keys.join(',')}');
        if (path.endsWith('/items')) {
          order = {
            'total': 30000,
            'items': [line(false)],
          };
        } else if (request.method == 'PATCH') {
          order = {
            'total': 30000,
            'items': [line(true)],
          };
        } else {
          expect(body['expected_total'], 30000);
          expect(body['cash_received'], 50000);
          order = null;
          return _json({
            'order_code': 'TTB-261226-009',
            'total': 30000,
            'change': 20000,
            'payment_method': 'cash',
          });
        }
        return _json({});
      }),
    );
    await tester.pumpWidget(TamBongApp(api: api));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('pos_tables')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add_table')), findsNothing); // nhân viên
    await tester.tap(find.byKey(const Key('table_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('table_add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_product_5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('send_items')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('served_7')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('remove_7')), findsNothing); // đã ra
    await tester.tap(find.byKey(const Key('table_pay')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pay_cash_50000')));
    await tester.pumpAndSettle();
    expect(find.textContaining(formatPrice(20000)), findsOneWidget);
    await tester.tap(find.byKey(const Key('paid_done')));
    await tester.pumpAndSettle();

    expect(find.text('Trống'), findsOneWidget);
    expect(writes, [
      'POST /pos/tables/1/items request_id,items',
      'PATCH /pos/tables/1/items/7 served',
      'POST /pos/tables/1/pay payment_method,expected_total,cash_received',
    ]);
  });

  testWidgets('tách hóa đơn thu một phần; gộp bàn', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final writes = <String>[];
    Map<String, dynamic> table(int id) => {
      'id': '$id',
      'name': 'Bàn $id',
      'is_hidden': false,
      'order': {
        'total': 60000,
        'items': [
          {
            'id': 7,
            'product_name': 'Cơm sườn',
            'quantity': 2,
            'line_total': 60000,
            'toppings': [],
            'served': true,
          },
        ],
      },
    };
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
        if (path == '/pos/menu') {
          return _json({'categories': [], 'products': [], 'toppings': []});
        }
        if (request.method == 'GET') {
          return _json(path == '/pos/tables' ? [table(1), table(2)] : []);
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        writes.add('$path ${body.keys.join(',')}');
        if (path.endsWith('/quote')) return _json({'total': 30000});
        if (path.endsWith('/pay')) {
          expect(body['items'], [
            {'id': 7, 'quantity': 1},
          ]);
          return _json({
            'order_code': 'TTB-261226-010',
            'total': 30000,
            'change': 0,
            'payment_method': 'cash',
          });
        }
        return _json({});
      }),
    );
    await tester.pumpWidget(TamBongApp(api: api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_tables')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('table_1')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('table_split')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('split_plus_7')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('split_next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pay_cash_exact')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('paid_done')));
    await tester.pumpAndSettle();
    // Còn món nên vẫn ở màn bàn.
    expect(find.byKey(const Key('table_merge')), findsOneWidget);

    await tester.tap(find.byKey(const Key('table_merge')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('merge_to_2')));
    await tester.pumpAndSettle();
    expect(writes, [
      '/pos/tables/1/quote items',
      '/pos/tables/1/pay payment_method,expected_total,cash_received,items,request_id',
      '/pos/tables/1/merge to_table_id',
    ]);
  });
}
