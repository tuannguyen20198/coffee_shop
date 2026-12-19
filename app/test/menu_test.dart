// Trang chủ (lưới món, việc 7) và Chi tiết món (việc 23), với máy chủ giả.
import 'dart:async';

import 'package:caphe_go/main.dart';
import 'package:caphe_go/menu.dart';
import 'package:caphe_go/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// "29.000 đ" như app hiện (dấu cách không ngắt dòng trước "đ").
String vnd(String digits) => '$digits\u00A0đ';

void main() {
  late FakeAuthServer server;

  Future<void> openApp(WidgetTester tester, {bool settle = true}) async {
    usePhoneSize(tester);
    server = FakeAuthServer()..accept(sampleSession());
    await tester.pumpWidget(
      CaPheGoApp(
        httpClient: server.client,
        sessionStore: MemorySessionStore(sampleSession()),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }

  Future<void> openProduct(WidgetTester tester, int id) async {
    final card = find.byKey(Key('product_$id'));
    await tester.scrollUntilVisible(
      card,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(card);
    await tester.pumpAndSettle();
  }

  // Phần tử trong màn chi tiết có thể nằm dưới mép màn (ListView chỉ dựng phần đang thấy): cuộn tới trước.
  Future<Finder> reveal(WidgetTester tester, String key) async {
    final f = find.byKey(Key(key));
    await tester.scrollUntilVisible(
      f,
      100,
      scrollable: find.descendant(
        of: find.byKey(const Key('detail_body')),
        matching: find.byType(Scrollable),
      ),
    );
    return f;
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(await reveal(tester, key));
    await tester.pump();
  }

  String buttonLabel(WidgetTester tester) => tester
      .widget<Text>(
        find.descendant(
          of: find.byKey(const Key('add_to_cart_button')),
          matching: find.byType(Text),
        ),
      )
      .data!;
  bool buttonEnabled(WidgetTester tester) =>
      tester
          .widget<FilledButton>(
            find.descendant(
              of: find.byKey(const Key('add_to_cart_button')),
              matching: find.byType(FilledButton),
            ),
          )
          .onPressed !=
      null;
  bool chipSelected(WidgetTester tester, int optionId) =>
      tester.widget<ChoiceChip>(find.byKey(Key('option_$optionId'))).selected;

  group('Trang chủ', () {
    testWidgets('đang tải → lưới món theo nhóm, giá dạng 29.000 đ', (
      tester,
    ) async {
      usePhoneSize(tester);
      server = FakeAuthServer()..accept(sampleSession());
      server.hold = Completer<void>();
      await tester.pumpWidget(
        CaPheGoApp(
          httpClient: server.client,
          sessionStore: MemorySessionStore(sampleSession()),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('menu_loading')), findsOneWidget);

      server.hold!.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('menu_grid')), findsOneWidget);
      expect(find.text('Cà phê'), findsOneWidget);
      expect(find.text('Cà phê sữa đá'), findsOneWidget);
      expect(find.text(vnd('29.000')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('thực đơn trống → "Quán chưa có món nào đang bán"', (
      tester,
    ) async {
      usePhoneSize(tester);
      server = FakeAuthServer()..accept(sampleSession());
      server.menu = [];
      await tester.pumpWidget(
        CaPheGoApp(
          httpClient: server.client,
          sessionStore: MemorySessionStore(sampleSession()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('menu_empty')), findsOneWidget);
      expect(find.text('Quán chưa có món nào đang bán'), findsOneWidget);
    });

    testWidgets('lỗi → "Không tải được thực đơn" + Thử lại → có món', (
      tester,
    ) async {
      usePhoneSize(tester);
      server = FakeAuthServer()..accept(sampleSession());
      server.failing.add('/menu');
      await tester.pumpWidget(
        CaPheGoApp(
          httpClient: server.client,
          sessionStore: MemorySessionStore(sampleSession()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Không tải được thực đơn'), findsOneWidget);

      server.failing.clear();
      await tester.tap(find.byKey(const Key('error_retry')));
      await tester.pumpAndSettle();
      expect(find.text('Cà phê sữa đá'), findsOneWidget);
    });

    testWidgets('chạm một món → mở Chi tiết món của đúng món đó', (
      tester,
    ) async {
      await openApp(tester);
      await openProduct(tester, 2);
      expect(server.to('/menu/products/2'), hasLength(1));
      expect(find.widgetWithText(AppBar, 'Cà phê sữa đá'), findsOneWidget);
      expect(find.text('Cà phê phin với sữa đặc.'), findsOneWidget);
    });
  });

  group('Chi tiết món', () {
    testWidgets(
      'chọn sẵn mức mặc định; L thêm 10.000 đ; số lượng; giá trên nút đổi theo',
      (tester) async {
        await openApp(tester);
        await openProduct(tester, 2);

        expect(chipSelected(tester, 28), isTrue, reason: 'size M mặc định');
        expect(
          chipSelected(tester, 27),
          isTrue,
          reason: 'đá bình thường mặc định',
        );
        expect(
          chipSelected(tester, 32),
          isTrue,
          reason: 'đường bình thường mặc định',
        );
        expect(find.text('L · +${vnd('10.000')}'), findsOneWidget);
        expect(buttonLabel(tester), 'Thêm vào giỏ · ${vnd('29.000')}');

        await tapKey(tester, 'option_29'); // L
        expect(chipSelected(tester, 29), isTrue);
        expect(chipSelected(tester, 28), isFalse);
        expect(buttonLabel(tester), 'Thêm vào giỏ · ${vnd('39.000')}');

        await tester.tap(
          find.byKey(const Key('option_26')),
        ); // Ít đá: không thêm tiền
        await tapKey(tester, 'qty_plus');
        expect(
          tester.widget<Text>(find.byKey(const Key('qty_value'))).data,
          '2',
        );
        expect(buttonLabel(tester), 'Thêm vào giỏ · ${vnd('78.000')}');

        await tapKey(tester, 'qty_minus');
        expect(buttonLabel(tester), 'Thêm vào giỏ · ${vnd('39.000')}');
        expect(
          tester
              .widget<IconButton>(find.byKey(const Key('qty_minus')))
              .onPressed,
          isNull,
          reason: 'không xuống dưới 1',
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Thêm vào giỏ → thông báo ngắn, ở lại màn, giỏ nằm trên máy (không gọi server)',
      (tester) async {
        await openApp(tester);
        await openProduct(tester, 2);
        await tapKey(tester, 'option_29');
        final before = server.requests.length;

        await tester.tap(find.byKey(const Key('add_to_cart_button')));
        await tester.pump();
        expect(
          find.text('Đã thêm Cà phê sữa đá, size L vào giỏ'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(AppBar, 'Cà phê sữa đá'),
          findsOneWidget,
          reason: 'vẫn ở lại màn',
        );
        expect(
          server.requests.length,
          before,
          reason: 'giỏ nằm trên máy, chưa gọi server',
        );

        await tapKey(tester, 'qty_plus');
        await tester.tap(find.byKey(const Key('add_to_cart_button')));
        await tester.pump();
        expect(
          find.text('Đã thêm 2 Cà phê sữa đá, size L vào giỏ'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'món không có size/đá/đường (bánh): không có ô chọn, thông báo chỉ tên món',
      (tester) async {
        await openApp(tester);
        await openProduct(tester, 19);
        expect(find.text('Size'), findsNothing);
        expect(buttonLabel(tester), 'Thêm vào giỏ · ${vnd('35.000')}');
        await tester.tap(find.byKey(const Key('add_to_cart_button')));
        await tester.pump();
        expect(find.text('Đã thêm Bánh tiramisu vào giỏ'), findsOneWidget);
      },
    );

    testWidgets(
      'món không có mức mặc định: nhắc chọn đủ, khóa nút tới khi chọn đủ',
      (tester) async {
        usePhoneSize(tester);
        server = FakeAuthServer()..accept(sampleSession());
        server.menu = [
          {
            'id': 2,
            'name': 'Trà',
            'products': [
              product(
                8,
                'Trà sen vàng',
                39000,
                options: drinkOptions(withDefaults: false),
              ),
            ],
          },
        ];
        await tester.pumpWidget(
          CaPheGoApp(
            httpClient: server.client,
            sessionStore: MemorySessionStore(sampleSession()),
          ),
        );
        await tester.pumpAndSettle();
        await openProduct(tester, 8);

        expect(await reveal(tester, 'choose_all_hint'), findsOneWidget);
        expect(buttonEnabled(tester), isFalse);
        for (final id in [28, 25]) {
          await tester.tap(find.byKey(Key('option_$id')));
          await tester.pump();
        }
        expect(buttonEnabled(tester), isFalse);
        await tapKey(tester, 'option_30');
        expect(find.byKey(const Key('choose_all_hint')), findsNothing);
        expect(buttonEnabled(tester), isTrue);
      },
    );

    testWidgets('món tạm hết: hiện "Món tạm hết", khóa lựa chọn và nút', (
      tester,
    ) async {
      usePhoneSize(tester);
      server = FakeAuthServer()..accept(sampleSession());
      // Món còn trong thực đơn đã tải, nhưng vừa hết khi khách mở.
      server.menu = [
        {
          'id': 2,
          'name': 'Trà',
          'products': [product(7, 'Trà vải', 35000)],
        },
      ];
      await tester.pumpWidget(
        CaPheGoApp(
          httpClient: server.client,
          sessionStore: MemorySessionStore(sampleSession()),
        ),
      );
      await tester.pumpAndSettle();
      await openProduct(tester, 7);

      expect(find.byKey(const Key('sold_out_banner')), findsOneWidget);
      expect(buttonLabel(tester), 'Món tạm hết');
      expect(buttonEnabled(tester), isFalse);
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('option_29')))
            .onSelected,
        isNull,
      );
      expect(
        tester.widget<IconButton>(await reveal(tester, 'qty_plus')).onPressed,
        isNull,
      );
    });

    testWidgets(
      'không có món (404) → câu của server "Không tìm thấy món này."',
      (tester) async {
        await openApp(tester);
        server.products.remove(3);
        await openProduct(tester, 3);
        expect(find.byKey(const Key('detail_not_found')), findsOneWidget);
        expect(find.text('Không tìm thấy món này.'), findsOneWidget);
        expect(find.byKey(const Key('add_to_cart_button')), findsNothing);
      },
    );

    testWidgets('đang tải → lỗi → Thử lại → có món', (tester) async {
      await openApp(tester);
      server
        ..failing.add('/menu/products/2')
        ..hold = Completer<void>();
      final card = find.byKey(const Key('product_2'));
      await tester.tap(card);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('detail_loading')), findsOneWidget);
      expect(
        find.widgetWithText(AppBar, 'Cà phê sữa đá'),
        findsOneWidget,
        reason: 'tên món có ngay khi đang tải',
      );

      server.hold!.complete();
      server.hold = null;
      await tester.pumpAndSettle();
      expect(find.text('Không tải được món'), findsOneWidget);

      server.failing.clear();
      await tester.tap(find.byKey(const Key('error_retry')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detail_body')), findsOneWidget);
    });

    testWidgets('chế độ tối, chữ phóng to 1.3: màn chi tiết không tràn', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      usePhoneSize(tester);
      server = FakeAuthServer()..accept(sampleSession());
      await tester.pumpWidget(
        CaPheGoApp(
          httpClient: server.client,
          sessionStore: MemorySessionStore(sampleSession()),
          themeMode: ThemeMode.dark,
        ),
      );
      await tester.pumpAndSettle();
      await openProduct(tester, 2);
      await tapKey(tester, 'option_29');
      expect(tester.takeException(), isNull);
    });
  });

  test('previewPrice: giá M + phần cộng thêm của tùy chọn, nhân số lượng (chỉ để xem)', () {
    final p = MenuProduct.fromJson(product(2, 'Cà phê sữa đá', 29000))!;
    final l = p.options[OptionGroup.size]!.firstWhere((o) => o.name == 'L');
    final m = p.options[OptionGroup.size]!.firstWhere((o) => o.name == 'M');
    expect(previewPrice(p, [m], 1), 29000);
    expect(previewPrice(p, [l], 1), 39000);
    expect(previewPrice(p, [l], 3), 117000);
    expect(previewPrice(p, const [], 2), 58000);
  });

  test('đọc món từ server: thiếu ô thì bỏ qua, is_available mặc định true ở việc 7', () {
    expect(MenuProduct.fromJson({'id': 1, 'name': 'x'}), isNull);
    final p = MenuProduct.fromJson(product(2, 'Cà phê sữa đá', 29000))!;
    expect(p.isAvailable, isTrue);
    expect(p.options[OptionGroup.ice], hasLength(3));
    final hidden = MenuProduct.fromJson(sampleProducts()[7])!;
    expect(hidden.isAvailable, isFalse);
    expect(hidden.categoryName, 'Trà');
  });
}
