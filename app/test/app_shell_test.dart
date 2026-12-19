import 'package:caphe_go/main.dart';
import 'package:caphe_go/screens/profile_screen.dart';
import 'package:caphe_go/session.dart';
import 'package:caphe_go/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  // Tên màn đang thấy. Các tab khác vẫn nằm trong IndexedStack nhưng bị ẩn (offstage),
  // finder mặc định bỏ qua chúng nên chỉ còn đúng một tên.
  // Tiêu đề thanh trên cùng của màn đang thấy (finder mặc định bỏ qua tab đang ẩn).
  String shownTitle(WidgetTester tester) =>
      (tester.widget<AppBar>(find.byType(AppBar)).title! as Text).data!;

  testWidgets('4 tab dưới đáy; bấm tab nào hiện đúng màn đó', (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(
      CaPheGoApp(
        httpClient: okServer(),
        sessionStore: MemorySessionStore(sampleSession()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationDestination), findsNWidgets(4));
    expect(shownTitle(tester), 'Trang chủ');
    for (final (key, title) in [
      ('tab_history', 'Lịch sử'),
      ('tab_points', 'Điểm'),
      ('tab_profile', 'Hồ sơ'),
      ('tab_home', 'Trang chủ'),
    ]) {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      expect(shownTitle(tester), title);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('chế độ tối: dùng theme tối, màu chủ vẫn #C2410C', (
    tester,
  ) async {
    usePhoneSize(tester);
    await tester.pumpWidget(
      CaPheGoApp(
        httpClient: okServer(),
        sessionStore: MemorySessionStore(sampleSession()),
        themeMode: ThemeMode.dark,
      ),
    );
    await tester.pumpAndSettle();
    final theme = Theme.of(tester.element(find.byType(NavigationBar)));
    expect(theme.brightness, Brightness.dark);
    expect(theme.colorScheme.primary, brandColor);
  });

  testWidgets(
    'Hồ sơ (bản chạy thử): mở được từng màn phụ, đúng tên trong man-hinh.md',
    (tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(
        CaPheGoApp(
          httpClient: okServer(),
          sessionStore: MemorySessionStore(sampleSession()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tab_profile')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dev_screen_list')), findsOneWidget);

      const expected = [
        'Màn chào',
        'Chi tiết món',
        'Giỏ hàng',
        'Thanh toán',
        'Theo dõi đơn',
        'Thông báo',
        'Quản lý của quán',
      ];
      expect(devScreens.map((s) => s.title), expected);
      for (final s in devScreens) {
        final tile = find.byKey(Key('dev_open_${s.key}'));
        await tester.scrollUntilVisible(tile, 100);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(shownTitle(tester), s.title);
        expect(find.widgetWithText(AppBar, s.title), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Hồ sơ (bản phát hành): không có danh sách màn chạy thử', (
    tester,
  ) async {
    final auth = await signedInAuth();
    await tester.pumpWidget(
      themed(ProfileScreen(auth: auth, showDevList: false)),
    );
    expect(find.byKey(const Key('logout_button')), findsOneWidget);
    expect(find.byKey(const Key('dev_screen_list')), findsNothing);
    expect(find.byKey(const Key('dev_open_cart')), findsNothing);
  });
}
