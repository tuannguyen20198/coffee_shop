import 'package:caphe_go/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  testWidgets(
    'thẻ món: tên, giá dạng "29.000 đ", bấm được, không tràn ở 360 px',
    (tester) async {
      usePhoneSize(tester);
      var taps = 0;
      await tester.pumpWidget(
        themed(
          GridView.count(
            crossAxisCount: 2,
            childAspectRatio: 0.72,
            children: [
              ProductCard(
                name: 'Cà phê muối kem phô mai thêm một dòng nữa',
                price: 29000,
                onTap: () => taps++,
              ),
              const ProductCard(name: 'Bạc xỉu', price: 1250000),
            ],
          ),
        ),
      );
      expect(find.text('29.000\u00A0đ'), findsOneWidget);
      expect(find.text('1.250.000\u00A0đ'), findsOneWidget);
      await tester.tap(find.text('29.000\u00A0đ'));
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('nút chính: đang chờ thì khóa và hiện vòng xoay', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      themed(PrimaryButton(label: 'Gửi mã', onPressed: () => taps++)),
    );
    await tester.tap(find.text('Gửi mã'));
    expect(taps, 1);

    await tester.pumpWidget(
      themed(
        PrimaryButton(label: 'Gửi mã', loading: true, onPressed: () => taps++),
      ),
    );
    expect(find.text('Gửi mã'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    expect(taps, 1);
  });

  testWidgets('ô nhập: có nhãn, gõ được, hiện lỗi', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      themed(
        AppTextField(
          label: 'Email',
          controller: controller,
          errorText: 'Email không đúng định dạng',
        ),
      ),
    );
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Email không đúng định dạng'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'lan@example.com');
    expect(controller.text, 'lan@example.com');
  });

  testWidgets('màn trống và màn lỗi; bấm Thử lại gọi lại', (tester) async {
    await tester.pumpWidget(
      themed(const EmptyView(message: 'Chưa có đơn nào')),
    );
    expect(find.text('Chưa có đơn nào'), findsOneWidget);

    var retries = 0;
    await tester.pumpWidget(
      themed(
        ErrorView(message: 'Không tải được thực đơn', onRetry: () => retries++),
        brightness: Brightness.dark,
      ),
    );
    expect(find.text('Không tải được thực đơn'), findsOneWidget);
    await tester.tap(find.byKey(const Key('error_retry')));
    expect(retries, 1);
  });
}
