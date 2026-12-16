import 'dart:async';

import 'package:caphe_go/config.dart';
import 'package:caphe_go/main.dart';
import 'package:caphe_go/theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Máy chủ giả luôn trả {"data":{"status":"ok"}} — để test không gọi mạng thật.
http.Client okServer() =>
    MockClient((_) async => http.Response('{"data":{"status":"ok"}}', 200));

void main() {
  test('formatPrice thêm dấu chấm phân cách hàng nghìn', () {
    expect(formatPrice(29000), '29.000đ');
    expect(formatPrice(1250000), '1.250.000đ');
    expect(formatPrice(500), '500đ');
  });

  // Kiểm tra trên màn 360 px, cả cỡ chữ thường lẫn chữ phóng to.
  for (final scale in [1.0, 1.3]) {
    testWidgets(
      'Màn giới thiệu hiển thị đủ, không tràn ở 360 px (chữ x$scale)',
      (tester) async {
        tester.view.physicalSize = const Size(360 * 3, 740 * 3);
        tester.view.devicePixelRatio = 3;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await tester.pumpWidget(CaPheGoApp(httpClient: okServer()));

        expect(find.text('CàPhê Go'), findsOneWidget);
        expect(find.text('Đặt trước, lấy liền'), findsOneWidget);
        expect(find.textContaining('7:00 – 22:00'), findsOneWidget);
        expect(menuItems, hasLength(4));

        for (final item in menuItems) {
          await tester.scrollUntilVisible(
            find.byKey(Key('item_${item.id}')),
            100,
          );
          expect(find.text(item.name), findsOneWidget);
          expect(find.text(formatPrice(item.price)), findsOneWidget);
        }

        // Lỗi RenderFlex overflow sẽ làm takeException khác null.
        expect(tester.takeException(), isNull);
      },
    );
  }

  group('Kiểm tra dữ liệu đặt trước', () {
    test('họ tên phải từ hai từ trở lên', () {
      expect(validateName(''), isNotNull);
      expect(validateName('An'), isNotNull);
      expect(validateName('   An   '), isNotNull);
      expect(validateName('Nguyễn An'), isNull);
      expect(validateName('  Trần   Thị  Bình '), isNull);
    });

    test('số điện thoại đúng 10 số, bắt đầu bằng 0', () {
      expect(validatePhone('0912345678'), isNull);
      expect(validatePhone(' 0912345678 '), isNull);
      expect(validatePhone('912345678'), isNotNull); // 9 số
      expect(validatePhone('09123456789'), isNotNull); // 11 số
      expect(validatePhone('1912345678'), isNotNull); // không bắt đầu bằng 0
      expect(validatePhone('09123a5678'), isNotNull); // có chữ
      expect(validatePhone('0912 345 678'), isNotNull); // có khoảng trắng giữa
    });

    test('giờ lấy sau hiện tại ít nhất 10 phút', () {
      final now = DateTime(2026, 12, 7, 8, 0);
      expect(validatePickupTime(null, now), isNotNull);
      expect(
        validatePickupTime(const TimeOfDay(hour: 7, minute: 30), now),
        isNotNull,
      );
      expect(
        validatePickupTime(const TimeOfDay(hour: 8, minute: 9), now),
        isNotNull,
      );
      expect(
        validatePickupTime(const TimeOfDay(hour: 8, minute: 10), now),
        isNull,
      );
      expect(
        validatePickupTime(const TimeOfDay(hour: 9, minute: 0), now),
        isNull,
      );
    });
  });

  testWidgets('Nút Đặt trước trên thẻ mở bottom sheet đúng món', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(CaPheGoApp(httpClient: okServer()));
    final button = find.byKey(const Key('preorder_tra_dao'));
    // Cuộn cho cả nút (nằm ở đáy thẻ) lọt hẳn vào màn hình rồi mới bấm.
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.byType(PreorderSheet), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('preorder_item_name')),
        matching: find.textContaining('Trà đào'),
        matchRoot: true,
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Gửi sai hiện chữ đỏ dưới ô; gửi đúng đóng sheet + SnackBar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    // Cố định "bây giờ" là 8:00 để test không phụ thuộc giờ chạy.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPreorderSheet(
                context,
                menuItems.first,
                clock: () => DateTime(2026, 12, 7, 8, 0),
              ),
              child: const Text('mở'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();

    // Gửi khi còn trống: 3 lỗi hiện ngay dưới ô, không có hộp thoại.
    await tester.tap(find.byKey(const Key('preorder_submit')));
    await tester.pump();
    expect(find.text('Nhập họ tên từ hai từ trở lên'), findsOneWidget);
    expect(
      find.text('Số điện thoại phải có đúng 10 số, bắt đầu bằng 0'),
      findsOneWidget,
    );
    expect(find.text('Chọn giờ lấy'), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(PreorderSheet), findsOneWidget);

    // Nhập đúng: họ tên, số điện thoại, chọn giờ gợi ý (8:15).
    await tester.enterText(find.byKey(const Key('preorder_name')), 'Nguyễn An');
    await tester.enterText(
      find.byKey(const Key('preorder_phone')),
      '0912345678',
    );
    await tester.tap(find.byKey(const Key('preorder_time')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chọn'));
    await tester.pumpAndSettle();
    expect(find.text('08:15'), findsOneWidget);

    await tester.tap(find.byKey(const Key('preorder_submit')));
    await tester.pumpAndSettle();

    expect(find.byType(PreorderSheet), findsNothing);
    expect(find.text('Đã ghi nhận đơn đặt trước'), findsOneWidget);
    final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snackBar.duration, const Duration(seconds: 3));
  });

  group('Chọn số lượng (+ và −)', () {
    // Mở app ở màn 360 px, "bây giờ" cố định 8:00.
    Future<void> pumpApp(WidgetTester tester) async {
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        CaPheGoApp(
          httpClient: okServer(),
          clock: () => DateTime(2026, 12, 7, 8, 0),
        ),
      );
    }

    // Cuộn tới nút rồi bấm.
    Future<void> tapKey(WidgetTester tester, String key) async {
      final finder = find.byKey(Key(key));
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    String qty(WidgetTester tester, String id) =>
        tester.widget<Text>(find.byKey(Key('qty_$id'))).data!;

    bool enabled(WidgetTester tester, String key) =>
        tester.widget<IconButton>(find.byKey(Key(key))).onPressed != null;

    testWidgets('+ tăng, − giảm, giữ trong 0..99, món khác không đổi', (
      tester,
    ) async {
      await pumpApp(tester);

      // Ban đầu 0: nút − mờ, bấm không có tác dụng.
      expect(qty(tester, 'ca_phe_sua'), '0');
      expect(enabled(tester, 'remove_ca_phe_sua'), isFalse);
      await tapKey(tester, 'remove_ca_phe_sua');
      expect(qty(tester, 'ca_phe_sua'), '0');

      await tapKey(tester, 'add_ca_phe_sua');
      await tapKey(tester, 'add_ca_phe_sua');
      expect(qty(tester, 'ca_phe_sua'), '2');
      expect(enabled(tester, 'remove_ca_phe_sua'), isTrue);

      await tapKey(tester, 'remove_ca_phe_sua');
      expect(qty(tester, 'ca_phe_sua'), '1');
      expect(qty(tester, 'bac_xiu'), '0');

      // Lên tới 99 thì nút + mờ, bấm thêm vẫn 99.
      for (var i = 0; i < 98; i++) {
        await tester.tap(find.byKey(const Key('add_ca_phe_sua')));
        await tester.pump();
      }
      expect(qty(tester, 'ca_phe_sua'), '99');
      expect(enabled(tester, 'add_ca_phe_sua'), isFalse);
      await tapKey(tester, 'add_ca_phe_sua');
      expect(qty(tester, 'ca_phe_sua'), '99');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Dòng tổng hiện khi có món, cộng đúng số món và tiền', (
      tester,
    ) async {
      await pumpApp(tester);
      expect(find.byKey(const Key('total_bar')), findsNothing);

      await tapKey(tester, 'add_ca_phe_sua');
      await tapKey(tester, 'add_ca_phe_sua');
      await tapKey(tester, 'add_bac_xiu');

      // 2 × 29.000 + 32.000 = 90.000đ
      expect(find.byKey(const Key('total_bar')), findsOneWidget);
      expect(find.text('Tổng: 3 món'), findsOneWidget);
      expect(find.text('90.000đ'), findsOneWidget);

      // Bớt hết thì dòng tổng biến mất.
      await tapKey(tester, 'remove_ca_phe_sua');
      await tapKey(tester, 'remove_ca_phe_sua');
      await tapKey(tester, 'remove_bac_xiu');
      expect(find.byKey(const Key('total_bar')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Đặt trước mang theo số lượng; đặt xong số về 0', (
      tester,
    ) async {
      await pumpApp(tester);

      // Chưa chọn gì: bảng đặt trước tính 1 phần.
      await tapKey(tester, 'preorder_tra_dao');
      expect(
        tester.widget<Text>(find.byKey(const Key('preorder_item_name'))).data,
        'Trà đào × 1 · 35.000đ',
      );
      Navigator.of(tester.element(find.byType(PreorderSheet))).pop();
      await tester.pumpAndSettle();

      // Chọn 2 phần rồi đặt.
      await tapKey(tester, 'add_tra_dao');
      await tapKey(tester, 'add_tra_dao');
      await tapKey(tester, 'preorder_tra_dao');
      expect(
        tester.widget<Text>(find.byKey(const Key('preorder_item_name'))).data,
        'Trà đào × 2 · 70.000đ',
      );

      await tester.enterText(
        find.byKey(const Key('preorder_name')),
        'Nguyễn An',
      );
      await tester.enterText(
        find.byKey(const Key('preorder_phone')),
        '0912345678',
      );
      await tester.tap(find.byKey(const Key('preorder_time')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chọn'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('preorder_submit')));
      await tester.pumpAndSettle();

      expect(find.byType(PreorderSheet), findsNothing);
      expect(find.text('Đã ghi nhận đơn đặt trước'), findsOneWidget);
      expect(qty(tester, 'tra_dao'), '0');
      expect(find.byKey(const Key('total_bar')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Cấu hình + theme', () {
    test('địa chỉ server mặc định, không cần cờ khi chạy', () {
      expect(apiBaseUrl, 'http://localhost:3000/api/v1');
    });

    testWidgets('màu chủ của app là #C2410C', (tester) async {
      await tester.pumpWidget(CaPheGoApp(httpClient: okServer()));
      final context = tester.element(find.byType(IntroScreen));
      expect(Theme.of(context).colorScheme.primary, const Color(0xFFC2410C));
      expect(brandColor, const Color(0xFFC2410C));
    });
  });

  group('Kết nối máy chủ (GET /health)', () {
    Future<void> pumpWith(WidgetTester tester, http.Client client) async {
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(CaPheGoApp(httpClient: client));
      await tester.pumpAndSettle();
    }

    Text statusText(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const Key('server_status')));

    testWidgets('máy chủ trả ok → chữ xanh "Máy chủ trả về: ok"', (
      tester,
    ) async {
      final requested = <Uri>[];
      await pumpWith(
        tester,
        MockClient((request) async {
          requested.add(request.url);
          return http.Response('{"data":{"status":"ok"}}', 200);
        }),
      );

      expect(requested, [Uri.parse('http://localhost:3000/api/v1/health')]);
      expect(statusText(tester).data, 'Máy chủ trả về: ok');
      expect(statusText(tester).style?.color, ServerStatusBar.okColor);
      expect(find.byKey(const Key('server_retry')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('lỗi → chữ đỏ + Thử lại; bấm Thử lại khi máy chủ đã bật → ok', (
      tester,
    ) async {
      var serverUp = false;
      await pumpWith(
        tester,
        MockClient((_) async {
          if (!serverUp) throw http.ClientException('Connection refused');
          return http.Response('{"data":{"status":"ok"}}', 200);
        }),
      );

      expect(statusText(tester).data, 'Chưa kết nối được máy chủ');
      expect(statusText(tester).style?.color, ServerStatusBar.errorColor);
      expect(find.byKey(const Key('server_retry')), findsOneWidget);

      serverUp = true;
      await tester.tap(find.byKey(const Key('server_retry')));
      await tester.pumpAndSettle();
      expect(statusText(tester).data, 'Máy chủ trả về: ok');
      expect(find.byKey(const Key('server_retry')), findsNothing);
    });

    testWidgets('mã 500 hoặc JSON sai → coi như chưa kết nối', (tester) async {
      await pumpWith(
        tester,
        MockClient((_) async => http.Response('lỗi', 500)),
      );
      expect(statusText(tester).data, 'Chưa kết nối được máy chủ');

      await pumpWith(
        tester,
        MockClient((_) async => http.Response('{"status":"ok"}', 200)),
      );
      expect(statusText(tester).data, 'Chưa kết nối được máy chủ');
    });

    testWidgets('máy chủ không trả lời → hết 5 giây thì báo lỗi', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        CaPheGoApp(
          httpClient: MockClient(
            (_) => Completer<http.Response>().future, // treo mãi
          ),
        ),
      );
      expect(statusText(tester).data, 'Đang kết nối máy chủ…');
      await tester.pump(apiTimeout + const Duration(milliseconds: 1));
      expect(statusText(tester).data, 'Chưa kết nối được máy chủ');
    });

    testWidgets('chân màn có cả dòng tổng lẫn dòng máy chủ, không tràn', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpWith(tester, MockClient((_) async => http.Response('', 500)));
      final add = find.byKey(const Key('add_ca_phe_sua'));
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('total_bar')), findsOneWidget);
      expect(find.byKey(const Key('server_retry')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
