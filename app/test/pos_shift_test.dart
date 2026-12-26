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
