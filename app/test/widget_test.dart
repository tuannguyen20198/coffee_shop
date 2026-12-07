import 'package:caphe_go/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

        await tester.pumpWidget(const CaPheGoApp());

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

    await tester.pumpWidget(const CaPheGoApp());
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
}
