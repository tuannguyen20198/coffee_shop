import 'dart:convert';

import 'package:caphe_go/api_client.dart';
import 'package:caphe_go/main_shop.dart';
import 'package:caphe_go/models.dart';
import 'package:caphe_go/session.dart';
import 'package:caphe_go/shop/order_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

http.Response _json(Object data) => http.Response(
  jsonEncode({'data': data}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

ApiClient _api(
  List<Map<String, dynamic>> sent, {
  bool open = true,
  bool delivery = false,
  List<Map<String, dynamic>> zones = const [],
}) => ApiClient(
  store: MemorySessionStore(),
  httpClient: MockClient((request) async {
    if (request.url.path.endsWith('/shop/menu')) {
      return _json({
        'categories': [
          {'id': '1', 'name': 'Cơm sườn'},
        ],
        'products': [
          {'id': '5', 'category_id': '1', 'name': 'Cơm sườn', 'price': 30000},
        ],
        'toppings': [
          {'id': '2', 'name': 'Thêm bì', 'price': 7000},
        ],
        'open_time': '05:00',
        'close_time': '14:00',
        'accepting_online': open,
        'pickup_slots': open ? ['11:15', '11:30'] : <String>[],
        'delivery': {
          'enabled': delivery,
          'fee': 10000,
          'free_from': null,
          'zones': zones,
        },
      });
    }
    if (request.url.path.endsWith('/shop/quote')) {
      return _json({
        'subtotal': 30000,
        'discount': 0,
        'delivery_fee': 10000,
        'total': 40000,
      });
    }
    expect(request.headers.containsKey('authorization'), isFalse);
    if (request.url.path.endsWith('/shop/orders')) {
      sent.add(jsonDecode(request.body));
    }
    return _json({
      'order_code': 'TTB-261226-001',
      'status': 'pending',
      'progress': 'new',
      'total': 37000,
      'pickup_at': '2026-12-26T11:30:00+07:00',
      'items': [],
    });
  }),
);

void main() {
  testWidgets('khách chọn món, đặt hàng không cần đăng nhập, xem trạng thái', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sent = <Map<String, dynamic>>[];
    final store = MemoryOrderStore();
    await tester.pumpWidget(ShopApp(api: _api(sent), store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('pos_product_5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_topping_2')));
    await tester.tap(find.byKey(const Key('pos_line_done')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shop_cart')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('shop_place')));
    await tester.pumpAndSettle();
    expect(sent, isEmpty); // thiếu tên và số điện thoại

    await tester.enterText(find.byKey(const Key('shop_name')), 'Lan');
    await tester.enterText(find.byKey(const Key('shop_phone')), '0901 234 567');
    await tester.tap(find.byKey(const Key('slot_11:30')));
    await tester.tap(find.byKey(const Key('shop_place')));
    await tester.pumpAndSettle();

    expect(sent.single['phone'], '0901234567');
    expect(sent.single['pickup_time'], '11:30');
    expect(sent.single['items'][0]['toppings'], [
      {'id': 2, 'quantity': 1},
    ]);
    expect(find.byKey(const Key('shop_success')), findsOneWidget);
    expect(find.text('Đã gửi đơn, chờ quán nhận'), findsOneWidget);
    expect(store.orders.single.code, 'TTB-261226-001');
  });

  testWidgets('giao tận nơi: cần địa chỉ, tổng có phí lấy từ server', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sent = <Map<String, dynamic>>[];
    await tester.pumpWidget(
      ShopApp(api: _api(sent, delivery: true), store: MemoryOrderStore()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_product_5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_line_done')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shop_cart')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('shop_delivery')));
    await tester.pumpAndSettle();
    expect(find.text('Tổng cộng: ${formatPrice(40000)}'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('shop_name')), 'Lan');
    await tester.enterText(find.byKey(const Key('shop_phone')), '0901234567');
    await tester.tap(find.byKey(const Key('shop_place')));
    await tester.pumpAndSettle();
    expect(sent, isEmpty); // thiếu địa chỉ

    await tester.enterText(find.byKey(const Key('shop_address')), '12 Lê Lợi');
    await tester.tap(find.byKey(const Key('shop_place')));
    await tester.pumpAndSettle();
    expect(sent.single['delivery_address'], '12 Lê Lợi');
    expect(sent.single['expected_total'], 40000);
  });

  testWidgets('quán chia khu: phải chọn khu rồi mới đặt', (tester) async {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sent = <Map<String, dynamic>>[];
    await tester.pumpWidget(
      ShopApp(
        api: _api(
          sent,
          delivery: true,
          zones: [
            {'id': '4', 'name': 'Phường 1', 'fee': 10000},
          ],
        ),
        store: MemoryOrderStore(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_product_5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_line_done')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shop_cart')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shop_delivery')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('shop_name')), 'Lan');
    await tester.enterText(find.byKey(const Key('shop_phone')), '0901234567');
    await tester.enterText(find.byKey(const Key('shop_address')), '12 Lê Lợi');
    await tester.tap(find.byKey(const Key('shop_place')));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
    expect(find.text('Chọn khu vực giao.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('zone_4')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shop_place')));
    await tester.pumpAndSettle();
    expect(sent.single['zone_id'], 4);
  });

  testWidgets('quán đóng: xem được món nhưng không thêm vào giỏ', (
    tester,
  ) async {
    await tester.pumpWidget(
      ShopApp(api: _api([], open: false), store: MemoryOrderStore()),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('không nhận đơn online'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pos_product_5')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shop_cart')), findsNothing);
  });
}
