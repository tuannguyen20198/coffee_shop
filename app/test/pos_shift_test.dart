import 'dart:convert';

import 'package:caphe_go/api_client.dart';
import 'package:caphe_go/main_pos.dart';
import 'package:caphe_go/models.dart';
import 'package:caphe_go/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

http.Response _json(Object? data) => http.Response(
  jsonEncode({'data': data}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  testWidgets('chủ quán xem cảnh báo và đối chiếu chuyển khoản', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    int? counted;
    Map<String, dynamic> shift() => {
      'id': 3,
      'opened_at': '2026-12-26T05:00:00+07:00',
      'closed_at': '2026-12-26T14:00:00+07:00',
      'opening_cash': 500000,
      'cash_sales': 300000,
      'refunds': 0,
      'paid_out': 0,
      'expected_cash': 800000,
      'counted_cash': 800000,
      'difference': 0,
      'note': null,
      'transfer_sales': 90000,
      'debt_sales': 60000,
      'debt_repaid_cash': 0,
      'debt_repaid_transfer': 10000,
      'expected_transfer': 100000,
      'counted_transfer': counted,
      'transfer_difference': counted == null ? null : counted! - 100000,
    };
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
        final path = request.url.path.split('/api/v1').last;
        if (path == '/pos/menu') {
          return _json({'categories': [], 'products': [], 'toppings': []});
        }
        if (path == '/pos/admin/shifts') return _json([shift()]);
        if (path == '/pos/admin/shifts/3/transfer') {
          counted = jsonDecode(request.body)['counted_transfer'];
          return _json(shift());
        }
        if (path == '/pos/shift') return _json(null);
        if (path == '/pos/reports/day') {
          return _json({
            'revenue': 0,
            'orders': 0,
            'average_order': 0,
            'cash_revenue': 0,
            'transfer_revenue': 0,
            'peak_revenue': 0,
            'items_sold': 0,
            'yesterday_revenue': 0,
            'by_hour': [],
            'last_7_days': [],
            'dishes': [],
            'toppings': [],
            'alerts': {
              'low_stock': [
                {'name': 'Sườn', 'stock': 2, 'unit': 'kg'},
              ],
              'debtors': 1,
              'debt_total': 45000,
              'open_shift': null,
            },
          });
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

    await tap(find.byKey(const Key('pos_dashboard')));
    expect(find.text('Sắp hết: Sườn (còn 2 kg)'), findsOneWidget);
    expect(find.text('1 khách còn nợ ${formatPrice(45000)}'), findsOneWidget);
    expect(find.byKey(const Key('alert_shift')), findsNothing);
    await tap(find.byType(BackButton));

    await tap(find.byKey(const Key('pos_shift')));
    expect(find.text('Chưa đối chiếu chuyển khoản'), findsOneWidget);
    await tap(find.byKey(const Key('transfer_3')));
    await tester.enterText(find.byKey(const Key('transfer_amount')), '95.000');
    await tap(find.byKey(const Key('transfer_save')));
    expect(counted, 95000);
    expect(
      find.text('Ngân hàng ${formatPrice(95000)} · Hụt ${formatPrice(5000)}'),
      findsOneWidget,
    );
  });

  testWidgets('nhân viên chốt ca và bấm xong món ở bếp', (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var open = true;
    var cooking = true;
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
          if (path == '/pos/shift/close') {
            open = false;
            return _json({
              'opened_at': '2026-12-26T05:00:00+07:00',
              'closed_at': '2026-12-26T14:00:00+07:00',
              'opening_cash': 500000,
              'cash_sales': 300000,
              'refunds': 0,
              'paid_out': 0,
              'expected_cash': 800000,
              'counted_cash': 790000,
              'difference': -10000,
              'note': null,
            });
          }
          cooking = false;
          return _json([]);
        }
        if (path == '/pos/shift') {
          return _json(
            open
                ? {
                    'opened_at': '2026-12-26T05:00:00+07:00',
                    'opening_cash': 500000,
                    'expected_cash': null,
                  }
                : null,
          );
        }
        if (path == '/pos/kitchen') {
          return _json([
            if (cooking)
              {
                'order_code': 'TTB-261226-004',
                'source': 'table',
                'table_name': 'Bàn 3',
                'due_at': '2026-12-26T11:05:00+07:00',
                'items': [
                  {
                    'id': 8,
                    'product_name': 'Cơm sườn',
                    'quantity': 2,
                    'toppings': [],
                    'note': 'Ít cơm',
                  },
                ],
              },
          ]);
        }
        return _json([]);
      }),
    );
    await tester.pumpWidget(TamBongApp(api: api));
    await tester.pumpAndSettle();

    Future<void> openFromMenu(String key) async {
      await tester.tap(find.byKey(const Key('pos_more')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    await openFromMenu('pos_shift');
    expect(find.byKey(const Key('shift_expected')), findsNothing); // đếm mù
    await tester.enterText(find.byKey(const Key('shift_counted')), '790.000');
    await tester.tap(find.byKey(const Key('shift_close')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shift_close_confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Hụt ${formatPrice(10000)}'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('pos_kitchen'))); // ở thanh dưới
    await tester.pumpAndSettle();
    expect(find.text('2 × Cơm sườn'), findsOneWidget);
    await tester.tap(find.byKey(const Key('done_TTB-261226-004')));
    await tester.pumpAndSettle();
    expect(find.text('Hết món, nghỉ tay nhé'), findsOneWidget);
    expect(posts, [
      '/pos/shift/close {"counted_cash":790000,"paid_out":0,"note":""}',
      '/pos/kitchen/TTB-261226-004/done {"item_ids":[8]}',
    ]);
  });
}
