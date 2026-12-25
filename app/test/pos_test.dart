import 'dart:convert';

import 'package:caphe_go/api_client.dart';
import 'package:caphe_go/main_pos.dart';
import 'package:caphe_go/models.dart';
import 'package:caphe_go/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

http.Response _json(Object data, [int status = 200]) => http.Response(
  jsonEncode({'data': data}),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  testWidgets('chuyển khoản: lấy số tiền từ server, xác nhận rồi mới tạo đơn', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final orders = <Map<String, dynamic>>[];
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
        final path = request.url.path;
        if (path.endsWith('/pos/menu')) {
          return _json({
            'categories': [],
            'products': [
              {'id': '5', 'category_id': '1', 'name': 'Cơm bì', 'price': 25000},
            ],
            'toppings': [],
          });
        }
        if (path.endsWith('/pos/quote')) return _json({'total': 27000});
        orders.add(jsonDecode(request.body));
        return _json({
          'order_code': 'TTB-261225-002',
          'total': 27000,
          'change': null,
          'payment_method': 'vietqr',
        }, 201);
      }),
    );
    await tester.pumpWidget(TamBongApp(api: api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_product_5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_open_cart')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_pay_transfer')));
    await tester.pumpAndSettle();
    expect(find.text(formatPrice(27000)), findsOneWidget);
    expect(orders, isEmpty);
    await tester.tap(find.byKey(const Key('pos_transfer_confirm')));
    await tester.pumpAndSettle();

    expect(orders.single['payment_method'], 'vietqr');
    expect(orders.single['transfer_amount'], 27000);
    expect(orders.single.containsKey('cash_received'), isFalse);
    expect(find.textContaining('Đã nhận chuyển khoản'), findsOneWidget);
  });

  for (final size in const [Size(1280, 800), Size(400, 800)]) {
    testWidgets('bán một đơn có topping, hiện tiền thừa (rộng ${size.width})', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Map<String, dynamic>? sent;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/pos/menu')) {
          return _json({
            'categories': [
              {'id': '1', 'name': 'Cơm sườn'},
            ],
            'products': [
              {
                'id': '5',
                'category_id': '1',
                'name': 'Cơm sườn',
                'price': 35000,
                'image_url': null,
                'is_hidden': false,
              },
            ],
            'toppings': [
              {'id': '2', 'name': 'Thêm trứng', 'price': 7000},
            ],
          });
        }
        sent = jsonDecode(request.body);
        return _json({
          'order_code': 'TTB-261225-001',
          'total': 42000,
          'change': 8000,
        }, 201);
      });
      final api = ApiClient(
        httpClient: client,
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
      );
      await tester.pumpWidget(TamBongApp(api: api));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('pos_product_5')));
      await tester.pumpAndSettle();
      if (size.width < 900) {
        await tester.tap(find.byKey(const Key('pos_open_cart')));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(const Key('pos_line_0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pos_topping_2')));
      await tester.tap(find.text('Ít cơm'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pos_line_done')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pos_pay_cash')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pos_cash_50000')));
      await tester.pumpAndSettle();

      expect(sent!['cash_received'], 50000);
      expect(sent!['items'], [
        {
          'product_id': 5,
          'quantity': 1,
          'toppings': [
            {'id': 2, 'quantity': 1},
          ],
          'note': 'Ít cơm',
        },
      ]);
      expect(find.byKey(const Key('pos_change')), findsOneWidget);
    });
  }
}
