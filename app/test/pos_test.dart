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
  testWidgets('nhập hàng còn nợ: gửi số lượng, giá, số trả trước', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Map<String, dynamic>? saved;
    final api = ApiClient(
      store: MemorySessionStore(
        Session(
          accessToken: 'a',
          accessExpiresAt: DateTime.now().add(const Duration(hours: 1)),
          refreshToken: 'r',
          user: const SessionUser(id: 1, email: 'c@example.com', role: 'owner'),
        ),
      ),
      httpClient: MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/pos/menu')) {
          return _json({'categories': [], 'products': [], 'toppings': []});
        }
        if (path.endsWith('/pos/admin/suppliers')) {
          return _json([
            {'id': '4', 'name': 'Lò thịt', 'balance': 80000},
          ]);
        }
        if (path.endsWith('/pos/admin/ingredients')) {
          return _json([
            {'id': '9', 'name': 'Sườn', 'unit': 'kg'},
          ]);
        }
        if (request.method == 'POST') {
          saved = jsonDecode(request.body);
          return _json({'id': 1}, 201);
        }
        return _json([]);
      }),
    );
    await tester.pumpWidget(TamBongApp(api: api));
    await tester.pumpAndSettle();
    Future<void> tap(String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    await tap('pos_suppliers');
    await tap('add_purchase');
    await tap('pick_supplier_4');
    await tap('item_0_9');
    await tester.enterText(find.byKey(const Key('quantity_0')), '2,5');
    await tester.enterText(find.byKey(const Key('price_0')), '100.000');
    await tap('pay_part');
    await tester.enterText(find.byKey(const Key('paid')), '50.000');
    await tap('save_purchase');

    expect(saved?['supplier_id'], 4);
    expect(saved?['items'], [
      {'ingredient_id': 9, 'quantity': 2.5, 'unit_price': 100000},
    ]);
    expect(saved?['paid'], 50000);
    expect(saved?['method'], 'drawer');
  });

  testWidgets('chủ quán đổi quyền nhân viên và xem trước sau', (tester) async {
    tester.view.physicalSize = const Size(1280, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Map<String, dynamic>? saved;
    final api = ApiClient(
      store: MemorySessionStore(
        Session(
          accessToken: 'a',
          accessExpiresAt: DateTime.now().add(const Duration(hours: 1)),
          refreshToken: 'r',
          user: const SessionUser(id: 1, email: 'c@example.com', role: 'owner'),
        ),
      ),
      httpClient: MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/pos/menu')) {
          return _json({'categories': [], 'products': [], 'toppings': []});
        }
        if (path.endsWith('/pos/admin/permissions')) {
          return _json([
            {'key': 'sell', 'label': 'Bán hàng'},
            {'key': 'reports', 'label': 'Xem doanh thu'},
          ]);
        }
        if (path.endsWith('/permissions')) {
          saved = jsonDecode(request.body);
          return _json({'id': 7});
        }
        if (path.endsWith('/pos/admin/staff')) {
          return _json([
            {
              'id': 7,
              'email': 'nv@example.com',
              'role': 'staff',
              'permissions': ['sell'],
            },
          ]);
        }
        if (path.endsWith('/pos/admin/activity')) {
          return _json([
            {
              'time': '09:30',
              'actor': 'c@example.com',
              'kind': 'price',
              'message': 'Đổi giá món Cơm bì',
              'changes': [
                {'label': 'Giá', 'before': '22.000 đ', 'after': '25.000 đ'},
              ],
            },
          ]);
        }
        return _json([]);
      }),
    );
    await tester.pumpWidget(TamBongApp(api: api));
    await tester.pumpAndSettle();
    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.byKey(const Key('pos_menu_admin')));
    await tap(find.text('Nhân viên'));
    await tap(find.byKey(const Key('staff_7')));
    await tap(find.byKey(const Key('perm_reports')));
    await tap(find.byKey(const Key('perm_save')));
    expect(saved?['permissions'], ['sell', 'reports']);

    await tap(find.byType(BackButton));
    await tap(find.byKey(const Key('pos_activity')));
    await tap(find.text('Đổi giá món Cơm bì'));
    expect(find.text('Trước: 22.000 đ'), findsOneWidget);
    expect(find.text('Sau: 25.000 đ'), findsOneWidget);
  });

  testWidgets('nhân viên chỉ thấy mục được cấp quyền', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
        if (request.url.path.endsWith('/pos/menu')) {
          return _json({
            'categories': [],
            'products': [],
            'toppings': [],
            'permissions': ['sell', 'reports'],
          });
        }
        return _json([]);
      }),
    );
    await tester.pumpWidget(TamBongApp(api: api));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pos_sell')), findsOneWidget);
    expect(find.byKey(const Key('pos_orders')), findsOneWidget);
    expect(find.byKey(const Key('pos_tables')), findsNothing);
    expect(find.byKey(const Key('pos_kitchen')), findsNothing);
    await tester.tap(find.byKey(const Key('pos_more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pos_dashboard')), findsOneWidget);
    expect(find.byKey(const Key('pos_shift')), findsNothing);
    expect(find.byKey(const Key('pos_debts')), findsNothing);
    expect(find.byKey(const Key('pos_activity')), findsNothing);
  });

  testWidgets('chủ quán xem khách hàng và đơn đã mua', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final asked = <String>[];
    Map<String, dynamic>? saved;
    final api = ApiClient(
      store: MemorySessionStore(
        Session(
          accessToken: 'a',
          accessExpiresAt: DateTime.now().add(const Duration(hours: 1)),
          refreshToken: 'r',
          user: const SessionUser(id: 1, email: 'c@example.com', role: 'owner'),
        ),
      ),
      httpClient: MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/pos/menu')) {
          return _json({'categories': [], 'products': [], 'toppings': []});
        }
        if (path.endsWith('/pos/admin/customers')) {
          asked.add(request.url.query);
          return _json([
            {
              'phone': '0901234567',
              'name': 'Anh Tư',
              'orders': 3,
              'spent': 120000,
              'debt': 30000,
              'points': 4,
              'last_at': '2026-12-26T09:30:00+07:00',
            },
          ]);
        }
        if (request.method == 'PUT') {
          saved = jsonDecode(request.body);
          return _json({});
        }
        if (path.endsWith('/pos/orders/search')) {
          return _json([
            {
              'order_code': 'TTB-261226-001',
              'status': 'paid',
              'total': 60000,
              'created_at': '2026-12-26T09:30:00+07:00',
              'items': [
                {'quantity': 2, 'product_name': 'Cơm sườn'},
              ],
            },
          ]);
        }
        return _json([]);
      }),
    );
    await tester.pumpWidget(TamBongApp(api: api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_customers')));
    await tester.pumpAndSettle();
    expect(find.textContaining('mua gần nhất 26/12 09:30'), findsOneWidget);
    expect(find.text(formatPrice(120000)), findsOneWidget);
    await tester.tap(find.byKey(const Key('sort_debt')));
    await tester.pumpAndSettle();
    expect(asked.last, contains('sort=debt'));
    await tester.tap(find.byKey(const Key('customer_0901234567')));
    await tester.pumpAndSettle();
    expect(find.text('2 × Cơm sườn'), findsOneWidget);
    await tester.tap(find.byKey(const Key('edit_customer')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('form_note')), 'Không hành');
    await tester.tap(find.byKey(const Key('form_save')));
    await tester.pumpAndSettle();
    expect(saved?['note'], 'Không hành');
  });

  testWidgets('tích điểm: xem điểm, đổi điểm, số tiền lấy từ server', (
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
              {
                'id': '5',
                'category_id': '1',
                'name': 'Phần đầy đủ',
                'price': 45000,
                'combo_items': [
                  {'product_id': 6, 'name': 'Cơm bì', 'quantity': 1},
                  {'product_id': 7, 'name': 'Trà đá', 'quantity': 2},
                ],
              },
            ],
            'toppings': [],
            'loyalty': {'enabled': true, 'needed': 10},
          });
        }
        if (path.endsWith('/pos/loyalty')) {
          return _json({'phone': '0901234567', 'points': 12, 'needed': 10});
        }
        if (path.endsWith('/pos/quote')) return _json({'total': 0});
        if (request.method == 'GET') return _json([]);
        orders.add(jsonDecode(request.body));
        return _json({
          'order_code': 'TTB-261226-001',
          'total': 0,
          'change': 0,
          'payment_method': 'cash',
        }, 201);
      }),
    );
    await tester.pumpWidget(TamBongApp(api: api));
    await tester.pumpAndSettle();
    expect(find.text('Gồm: Cơm bì, Trà đá ×2'), findsOneWidget);
    Future<void> tap(String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    await tap('pos_product_5');
    await tap('pos_open_cart');
    await tap('loyalty');
    await tester.enterText(
      find.byKey(const Key('loyalty_phone')),
      '0901234567',
    );
    await tap('loyalty_check');
    expect(find.textContaining('12 điểm'), findsOneWidget);
    await tap('loyalty_redeem');
    await tap('loyalty_done');
    await tap('pos_pay_cash');
    await tap('pos_cash_exact');

    expect(orders.single['phone'], '0901234567');
    expect(orders.single['redeem'], true);
    expect(orders.single['cash_received'], 0);
  });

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
