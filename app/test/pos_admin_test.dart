import 'dart:convert';

import 'package:caphe_go/api_client.dart';
import 'package:caphe_go/main_pos.dart';
import 'package:caphe_go/models.dart';
import 'package:caphe_go/pos/date_stepper.dart';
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

ApiClient _api(String role, List<String> calls) => ApiClient(
  store: MemorySessionStore(
    Session(
      accessToken: 'a',
      accessExpiresAt: DateTime.now().add(const Duration(hours: 1)),
      refreshToken: 'r',
      user: SessionUser(id: 1, email: 'x@example.com', role: role),
    ),
  ),
  httpClient: MockClient((request) async {
    final path = request.url.path.split('/api/v1').last;
    final query = request.url.hasQuery ? '?${request.url.query}' : '';
    final target = path == '/pos/orders' ? '$path$query' : path;
    calls.add('${request.method} $target ${request.body}'.trim());
    if (path == '/pos/menu') {
      return _json({
        'shop': {'name': 'TÁM TÁM BỒNG'},
        'categories': [
          {'id': '1', 'name': 'Cơm sườn'},
          {'id': '2', 'name': 'Nhóm trống'},
        ],
        'products': [
          {'id': '5', 'category_id': '1', 'name': 'Cơm sườn', 'price': 35000},
        ],
        'toppings': [],
      });
    }
    if (path.startsWith('/pos/attendance')) {
      return _json({'open': null, 'today': []});
    }
    if (path == '/pos/debts') {
      return _json([
        {'phone': '0901234567', 'name': 'Chú Ba', 'balance': 60000},
      ]);
    }
    if (path.startsWith('/pos/debts/')) {
      return _json({
        'phone': '0901234567',
        'name': 'Chú Ba',
        'balance': request.method == 'POST' ? 10000 : 60000,
        'entries': [],
      });
    }
    if (path == '/pos/orders/search') {
      expect(request.url.queryParameters['q'], '0901234');
      return _json([]);
    }
    if (path == '/pos/tables' ||
        path == '/pos/kitchen' ||
        path == '/pos/online-orders') {
      return _json([]);
    }
    if (path == '/pos/admin/activity') {
      return _json([
        {
          'time': '11:20',
          'actor': 'nv@example.com',
          'kind': 'cancel',
          'message': 'Hủy đơn TTB-261226-001',
        },
        {
          'time': '09:05',
          'actor': 'x@example.com',
          'kind': 'price',
          'message': 'Đổi giá món Cơm sườn',
        },
      ]);
    }
    if (path == '/pos/reports/day') {
      return _json({
        'revenue': 70000,
        'orders': 2,
        'average_order': 35000,
        'cash_revenue': 70000,
        'transfer_revenue': 0,
        'items_sold': 2,
        'peak_revenue': 35000,
        'yesterday_revenue': 35000,
        'by_hour': [
          {'hour': 11, 'revenue': 70000},
        ],
        'last_7_days': [
          {'day': '2026-12-26', 'revenue': 70000},
        ],
        'dishes': [
          {'name': 'Cơm sườn', 'quantity': 2, 'revenue': 70000},
        ],
        'toppings': [],
      });
    }
    if (path == '/pos/reports/profit') {
      return _json({
        'revenue': 90000,
        'cogs': 12000,
        'gross_profit': 78000,
        'operating_cost': 5000,
        'waste': 2000,
        'total_cost': 17000,
        'net_profit': 73000,
        'purchases': 7000,
        'cash_result': 78000,
        'expenses': [],
        'consumption': [],
        'missing_recipe': ['Cơm bì'],
      });
    }
    if (path == '/pos/admin/ingredients' && request.method == 'GET') {
      return _json([
        {
          'id': '3',
          'name': 'Gạo',
          'unit': 'kg',
          'stock': 2.5,
          'unit_cost': 20000,
          'is_low': true,
        },
      ]);
    }
    if (path == '/pos/admin/settings') {
      return _json({
        'open_time': '05:00',
        'close_time': '14:00',
        'online_mode': 'auto',
        'qr_image_url': null,
        'accepting_online': true,
      });
    }
    const lists = [
      '/pos/orders',
      '/pos/admin/discounts',
      '/pos/admin/staff',
      '/pos/admin/permissions',
      '/pos/admin/recipes',
    ];
    return _json(
      request.method == 'GET' && lists.contains(path) ? [] : {'id': 5},
    );
  }),
);

void main() {
  testWidgets('chủ quán xem doanh thu và đổi giá món', (tester) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    await tester.pumpWidget(TamBongApp(api: _api('owner', calls)));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('pos_dashboard')));
    await tester.pumpAndSettle();
    expect(find.textContaining('100% so với hôm qua'), findsOneWidget);
    await tester.tap(find.byKey(const Key('period_month')));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('pos_menu_admin')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin_product_5')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('edit_price')), '39000');
    await tester.tap(find.byKey(const Key('edit_save')));
    await tester.pumpAndSettle();

    expect(
      calls,
      contains(
        'PATCH /pos/admin/products/5 {"name":"Cơm sườn","price":39000,"category_id":1,"earns_point":false}',
      ),
    );
  });

  testWidgets('chủ quán tạo mã giảm giá và cấp quyền nhân viên', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    await tester.pumpWidget(TamBongApp(api: _api('owner', calls)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_menu_admin')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Giảm giá'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add_discount')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('discount_code')), 'COM10');
    await tester.enterText(find.byKey(const Key('discount_value')), '10');
    await tester.tap(find.byKey(const Key('discount_save')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Nhân viên'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('staff_email')),
      'nv@example.com',
    );
    await tester.tap(find.byKey(const Key('add_staff')));
    await tester.pumpAndSettle();

    expect(
      calls.where((c) => c.startsWith('POST /pos/admin/discounts')).single,
      contains('"code":"COM10","discount_type":"percent","discount_value":10'),
    );
    expect(calls, contains('POST /pos/admin/staff {"email":"nv@example.com"}'));
  });

  testWidgets('chủ quán nhập kho và xem lợi nhuận', (tester) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    await tester.pumpWidget(TamBongApp(api: _api('owner', calls)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_stock')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('stock_in_3')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('form_quantity')), '1,5');
    await tester.tap(find.byKey(const Key('form_save')));
    await tester.pumpAndSettle();
    expect(
      calls,
      contains(
        'POST /pos/admin/ingredients/3/moves '
        '{"kind":"in","quantity":1.5,"unit_price":20000,"note":""}',
      ),
    );

    await tester.tap(find.text('Lợi nhuận'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('profit_net_profit')), findsOneWidget);
    expect(find.text('Hao hụt (hỏng, xuất bỏ, kiểm kê thiếu)'), findsOneWidget);
    expect(
      find.textContaining('Chưa đặt định mức cho: Cơm bì'),
      findsOneWidget,
    );
  });

  testWidgets('xem ngày cũ; đổi tên và xóa nhóm món', (tester) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    await tester.pumpWidget(TamBongApp(api: _api('owner', calls)));
    await tester.pumpAndSettle();
    final yesterday = isoDay(
      todayInVietnam().subtract(const Duration(days: 1)),
    );

    await tester.tap(find.byKey(const Key('pos_orders')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('date_previous')));
    await tester.pumpAndSettle();
    expect(calls, contains('GET /pos/orders?date=$yesterday'));
    await tester.tap(find.byKey(const Key('date_next')));
    await tester.pumpAndSettle();
    expect(find.text('Hôm nay'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('pos_menu_admin')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('delete_category_1')), findsNothing);
    await tester.tap(find.byKey(const Key('rename_category_1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('edit_name')), 'Cơm phần');
    await tester.tap(find.byKey(const Key('edit_save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_category_2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_category_confirm')));
    await tester.pumpAndSettle();
    expect(
      calls,
      containsAll([
        'PATCH /pos/admin/categories/1 {"name":"Cơm phần"}',
        'DELETE /pos/admin/categories/2',
      ]),
    );
  });

  test('lùi theo tháng, tuần: nhãn và ngày gửi lên', () {
    final march = DateTime.utc(2026, 3, 31);
    expect(isoDay(shiftPeriod(march, 'month', -1)!), '2026-02-28');
    expect(
      periodLabel(DateTime.utc(2026, 3, 4), 'week'),
      'Tuần 02/03 – 08/03/2026',
    );
    expect(shiftPeriod(null, 'day', 1), isNull);
  });

  testWidgets('nhấn giữ để báo hết món; chủ quán đổi thứ tự', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    await tester.pumpWidget(TamBongApp(api: _api('owner', calls)));
    await tester.pumpAndSettle();
    await tester.longPress(find.byKey(const Key('pos_product_5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sold_out_confirm')));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /pos/products/5/sold-out {"sold_out":true}'));

    await tester.tap(find.byKey(const Key('pos_more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_menu_admin')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sort_mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('down_category_1')));
    await tester.pumpAndSettle();
    expect(calls, contains('PUT /pos/admin/categories/order {"ids":[2,1]}'));
  });

  testWidgets('nhân viên vào ca, không thấy giờ công của quán', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    await tester.pumpWidget(TamBongApp(api: _api('staff', calls)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_attendance')));
    await tester.pumpAndSettle();
    expect(find.text('Bạn chưa vào ca'), findsOneWidget);
    expect(find.text('Giờ công của quán'), findsNothing);
    await tester.tap(find.byKey(const Key('clock_button')));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /pos/attendance/in {}'));
    expect(calls.any((c) => c.contains('/pos/admin/attendance')), isFalse);
  });

  testWidgets('sổ nợ: xem khách nợ và thu một phần', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    await tester.pumpWidget(TamBongApp(api: _api('staff', calls)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_debts')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('debt_0901234567')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('debt_collect')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('collect_amount')), '50.000');
    await tester.tap(find.byKey(const Key('collect_cash')));
    await tester.pumpAndSettle();
    expect(
      calls.where((c) => c.startsWith('POST /pos/debts/0901234567/pay')).single,
      contains('"amount":50000,"method":"cash"'),
    );
    expect(find.textContaining(formatPrice(10000)), findsOneWidget);
  });

  testWidgets('tìm đơn theo số điện thoại', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    await tester.pumpWidget(TamBongApp(api: _api('staff', calls)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_orders')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('order_search')), '0901234');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(calls, contains('GET /pos/orders/search'));
    expect(find.byKey(const Key('date_label')), findsNothing);
    await tester.tap(find.byKey(const Key('order_search_clear')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('date_label')), findsOneWidget);
  });

  testWidgets('đặt số suất mỗi ngày cho món', (tester) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    await tester.pumpWidget(TamBongApp(api: _api('owner', calls)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_menu_admin')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin_product_5')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('edit_limit')), '20');
    await tester.tap(find.byKey(const Key('edit_save')));
    await tester.pumpAndSettle();
    expect(
      calls,
      contains(
        'PATCH /pos/admin/products/5 '
        '{"name":"Cơm sườn","price":35000,"category_id":1,"daily_limit":20,"earns_point":false}',
      ),
    );
  });

  testWidgets('chủ quán xem nhật ký và lọc theo loại', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(TamBongApp(api: _api('owner', [])));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_activity')));
    await tester.pumpAndSettle();
    expect(find.text('Hủy đơn TTB-261226-001'), findsOneWidget);
    expect(find.text('09:05 · x@example.com'), findsOneWidget);
    await tester.tap(find.byKey(const Key('filter_price')));
    await tester.pumpAndSettle();
    expect(find.text('Hủy đơn TTB-261226-001'), findsNothing);
    expect(find.text('Đổi giá món Cơm sườn'), findsOneWidget);
  });

  testWidgets('điện thoại: mục quản lý nằm trong nút ⋮', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(TamBongApp(api: _api('owner', [])));
    await tester.pumpAndSettle();
    expect(find.text('TÁM TÁM BỒNG'), findsOneWidget);
    expect(find.byKey(const Key('pos_dashboard')), findsNothing);

    // Thanh dưới: chuyển mục không cần nút quay lại, nút Back về mục Bán.
    for (final key in [
      'pos_tables',
      'pos_online',
      'pos_kitchen',
      'pos_orders',
    ]) {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      expect(find.byKey(const Key('pos_more')), findsNothing);
    }
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('TÁM TÁM BỒNG'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pos_more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_dashboard')));
    await tester.pumpAndSettle();
    expect(find.text('Doanh thu'), findsWidgets);
  });

  testWidgets('chủ quán sửa giờ và tạm đóng đơn online', (tester) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    await tester.pumpWidget(TamBongApp(api: _api('owner', calls)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_settings')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('settings_open')), '06:00');
    await tester.tap(find.byKey(const Key('mode_closed')));
    await tester.tap(find.byKey(const Key('settings_save')));
    await tester.pumpAndSettle();
    expect(
      calls,
      contains(
        'PUT /pos/admin/settings {"open_time":"06:00","close_time":"14:00",'
        '"online_mode":"closed","qr_image_url":"",'
        '"delivery_enabled":false,"loyalty_enabled":false,"delivery_fee":0,"free_delivery_from":null}',
      ),
    );
  });

  testWidgets('nhân viên không thấy doanh thu và quản lý thực đơn', (
    tester,
  ) async {
    await tester.pumpWidget(TamBongApp(api: _api('staff', [])));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pos_orders')), findsOneWidget);
    expect(find.byKey(const Key('pos_dashboard')), findsNothing);
    expect(find.byKey(const Key('pos_menu_admin')), findsNothing);
    expect(find.byKey(const Key('pos_activity')), findsNothing);
  });
}
