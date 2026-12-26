import 'dart:convert';

import 'package:caphe_go/api_client.dart';
import 'package:caphe_go/main_pos.dart';
import 'package:caphe_go/main_shop.dart';
import 'package:caphe_go/session.dart';
import 'package:caphe_go/shop/order_store.dart';
import 'package:caphe_go/shop/shop_slug.dart';
import 'package:caphe_go/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

http.Response _json(Object data, [int status = 200]) => http.Response(
  jsonEncode({'data': data}),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

const _menu = {
  'shop': {'name': 'Cơm Cô Ba', 'slug': 'com-co-ba'},
  'categories': [],
  'products': [],
  'toppings': [],
};

void main() {
  test('địa chỉ /shop/<slug> ra tên quán, địa chỉ khác thì không', () {
    String? slug(String url) => shopSlugFromUri(Uri.parse(url));
    expect(slug('http://x.vn/shop/com-co-ba'), 'com-co-ba');
    expect(slug('http://x.vn/shop/com-co-ba/#/'), 'com-co-ba');
    expect(slug('http://x.vn/'), isNull);
    expect(slug('http://x.vn/shop/Có%20dấu'), isNull);
  });

  test('màu quán: đúng dạng thì dùng, màu sáng thì chữ đậm', () {
    expect(parseHexColor('#AA3300'), const Color(0xFFAA3300));
    expect(parseHexColor('đỏ'), isNull);
    expect(
      buildPosTheme(const Color(0xFFFFE000)).colorScheme.onPrimary,
      isNot(const Color(0xFFFFFFFF)),
    );
  });

  testWidgets('trang khách hiện đúng tên, màu quán theo X-Shop', (
    tester,
  ) async {
    final shops = <String?>[];
    final api = ApiClient(
      shop: 'com-co-ba',
      store: MemorySessionStore(),
      httpClient: MockClient((request) async {
        shops.add(request.headers['x-shop']);
        if (request.url.path.endsWith('/shop/info')) {
          return _json({'name': 'Cơm Cô Ba', 'color': '#225533'});
        }
        return _json({
          ..._menu,
          'accepting_online': true,
          'open_time': '05:00',
          'close_time': '14:00',
          'pickup_slots': [],
          'delivery': {'enabled': false},
        });
      }),
    );
    await tester.pumpWidget(ShopApp(api: api, store: MemoryOrderStore()));
    await tester.pumpAndSettle();
    expect(find.text('Cơm Cô Ba'), findsOneWidget);
    expect(shops.toSet(), {'com-co-ba'});
    final theme = Theme.of(tester.element(find.text('Cơm Cô Ba')));
    expect(theme.colorScheme.primary, const Color(0xFF225533));
  });

  testWidgets('chưa thuộc quán nào: mở quán, rồi vào bán và xem đường dẫn', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Map<String, dynamic>? sent;
    final api = ApiClient(
      baseUrl: 'http://quan.test/api/v1',
      store: MemorySessionStore(
        Session(
          accessToken: 'a',
          accessExpiresAt: DateTime.now().add(const Duration(hours: 1)),
          refreshToken: 'r',
          user: const SessionUser(
            id: 1,
            email: 'moi@example.com',
            role: 'customer',
          ),
        ),
      ),
      httpClient: MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/shops')) {
          sent = jsonDecode(request.body);
          return _json({'slug': 'com-co-ba'}, 201);
        }
        if (path.endsWith('/me')) {
          return _json({'id': 1, 'email': 'moi@example.com', 'role': 'owner'});
        }
        if (path.endsWith('/pos/menu')) return _json(_menu);
        if (path.endsWith('/pos/admin/shop')) {
          return _json({'name': 'Cơm Cô Ba', 'slug': 'com-co-ba'});
        }
        return _json([]);
      }),
    );
    await tester.pumpWidget(TamBongApp(api: api));
    await tester.pumpAndSettle();
    Future<void> type(String field, String text) =>
        tester.enterText(find.byKey(Key('register_$field')), text);
    await type('shop_name', ' Cơm Cô Ba ');
    await type('owner_name', 'Ba');
    await type('phone', '0901112222');
    await type('address', '1 Lê Lợi');
    await tester.tap(find.byKey(const Key('register_submit')));
    await tester.pumpAndSettle();
    expect(sent, {
      'shop_name': 'Cơm Cô Ba',
      'owner_name': 'Ba',
      'phone': '0901112222',
      'address': '1 Lê Lợi',
    });
    expect(find.text('Cơm Cô Ba'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pos_shop_profile')));
    await tester.pumpAndSettle();
    expect(find.text('http://quan.test/shop/com-co-ba'), findsOneWidget);
    expect(find.text('http://quan.test/shop/com-co-ba/qr'), findsOneWidget);
    expect(find.byKey(const Key('shop_qr')), findsOneWidget);
  });

  testWidgets('Super Admin khóa quán; quán xem gói và gửi hỗ trợ', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final writes = <String>[];
    final api = ApiClient(
      store: MemorySessionStore(
        Session(
          accessToken: 'a',
          accessExpiresAt: DateTime.now().add(const Duration(hours: 1)),
          refreshToken: 'r',
          user: const SessionUser(id: 1, email: 'a@x.vn', role: 'owner'),
        ),
      ),
      httpClient: MockClient((request) async {
        final path = request.url.path;
        if (request.method != 'GET') {
          writes.add('${request.method} $path ${request.body}');
          return _json({});
        }
        if (path.endsWith('/pos/menu')) {
          return _json({..._menu, 'super_admin': true});
        }
        if (path.endsWith('/admin/overview')) {
          return _json({'shops': 2, 'revenue_month': 0, 'revenue_total': 0});
        }
        if (path.endsWith('/admin/shops')) {
          return _json([
            {'id': 7, 'name': 'Quán B', 'slug': 'b', 'status': 'active'},
          ]);
        }
        if (path.endsWith('/pos/admin/subscription')) {
          return _json({'plan': 'free', 'plans': [], 'payments': []});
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

    await tap(find.byKey(const Key('pos_platform')));
    await tap(find.text('Quán'));
    await tap(find.byKey(const Key('shop_menu_7')));
    await tap(find.text('Khóa quán'));
    expect(writes.last, contains('/admin/shops/7 {"status":"locked"}'));

    await tap(find.byType(BackButton));
    await tap(find.byKey(const Key('pos_service')));
    await tap(find.byKey(const Key('new_support')));
    await tester.enterText(find.byKey(const Key('form_message')), 'Cần giúp');
    await tap(find.byKey(const Key('form_save')));
    expect(writes.last, contains('/support {"message":"Cần giúp"}'));
  });

  testWidgets('khách quét mã bàn: gọi món, không chọn giờ lấy', (tester) async {
    Map<String, dynamic>? sent;
    final api = ApiClient(
      shop: 'com-co-ba',
      store: MemorySessionStore(),
      httpClient: MockClient((request) async {
        final path = request.url.path;
        if (request.method == 'POST') {
          sent = jsonDecode(request.body);
          return _json({'id': 1}, 201);
        }
        if (path.endsWith('/shop/info')) return _json({'name': 'Cơm Cô Ba'});
        if (path.endsWith('/shop/table/abcdef123456')) {
          return _json({'name': 'Bàn 3'});
        }
        return _json({
          'categories': [
            {'id': '1', 'name': 'Cơm'},
          ],
          'products': [
            {'id': '5', 'category_id': '1', 'name': 'Sườn', 'price': 35000},
          ],
          'toppings': [],
          'accepting_online': false,
          'open_time': '05:00',
          'close_time': '14:00',
          'pickup_slots': [],
          'delivery': {'enabled': false},
        });
      }),
    );
    await tester.pumpWidget(
      ShopApp(api: api, store: MemoryOrderStore(), tableToken: 'abcdef123456'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Gọi món Bàn 3'), findsOneWidget);
    await tester.tap(find.text('Sườn'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10)); // đóng khung chọn topping
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shop_cart')));
    await tester.pumpAndSettle();
    expect(sent?['items'], [
      {'product_id': 5, 'quantity': 1, 'toppings': []},
    ]);
    expect(find.text('Đã gửi món'), findsOneWidget);
    expect(
      tableTokenFromUri(Uri.parse('http://x/shop/a?ban=abcdef123456')),
      'abcdef123456',
    );
    expect(tableTokenFromUri(Uri.parse('http://x/shop/a?ban=<x>')), isNull);
  });

  testWidgets('quầy thấy bàn gọi món và bấm Nhận', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final writes = <String>[];
    var waiting = true;
    final api = ApiClient(
      store: MemorySessionStore(
        Session(
          accessToken: 'a',
          accessExpiresAt: DateTime.now().add(const Duration(hours: 1)),
          refreshToken: 'r',
          user: const SessionUser(id: 1, email: 'a@x.vn', role: 'owner'),
        ),
      ),
      httpClient: MockClient((request) async {
        final path = request.url.path;
        if (request.method == 'POST') {
          writes.add(path);
          waiting = false;
          return _json([]);
        }
        if (path.endsWith('/pos/menu')) return _json(_menu);
        if (path.endsWith('/pos/table-requests')) {
          return _json([
            if (waiting)
              {
                'id': 9,
                'table_name': 'Bàn 3',
                'total': 70000,
                'summary': [
                  {'name': 'Sườn', 'quantity': 2, 'toppings': [], 'note': null},
                ],
              },
          ]);
        }
        return _json([]);
      }),
    );
    await tester.pumpWidget(TamBongApp(api: api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_tables')));
    await tester.pumpAndSettle();
    expect(find.text('2 × Sườn'), findsOneWidget);
    await tester.tap(find.byKey(const Key('accept_9')));
    await tester.pumpAndSettle();
    expect(writes.single, endsWith('/pos/table-requests/9/accept'));
    expect(find.text('2 × Sườn'), findsNothing);
  });
}
