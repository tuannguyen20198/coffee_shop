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
}
