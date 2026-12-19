// Màn Đăng nhập và luồng đăng nhập / đăng xuất của cả app, với máy chủ giả.
import 'dart:async';
import 'dart:convert';

import 'package:caphe_go/api_client.dart';
import 'package:caphe_go/main.dart';
import 'package:caphe_go/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  late FakeAuthServer server;
  late MemorySessionStore store;

  Future<void> openApp(WidgetTester tester, {Session? session}) async {
    usePhoneSize(tester);
    server = FakeAuthServer();
    if (session != null) server.accept(session);
    store = MemorySessionStore(session);
    await tester.pumpWidget(
      CaPheGoApp(httpClient: server.client, sessionStore: store),
    );
    await tester.pumpAndSettle();
  }

  Finder field(String key) => find.descendant(
    of: find.byKey(Key(key)),
    matching: find.byType(EditableText),
  );
  String textOf(WidgetTester tester, String key) =>
      tester.widget<EditableText>(field(key)).controller.text;
  String? errorUnder(WidgetTester tester, String key) => tester
      .widget<TextField>(
        find.descendant(
          of: find.byKey(Key(key)),
          matching: find.byType(TextField),
        ),
      )
      .decoration
      ?.errorText;
  bool enabled(WidgetTester tester, String key) =>
      tester
          .widget<FilledButton>(
            find.descendant(
              of: find.byKey(Key(key)),
              matching: find.byType(FilledButton),
            ),
          )
          .onPressed !=
      null;

  Future<void> sendCode(WidgetTester tester, String email) async {
    await tester.enterText(field('email_field'), email);
    await tester.tap(find.byKey(const Key('send_code_button')));
    await tester.pumpAndSettle();
  }

  Future<void> enterCode(WidgetTester tester, String code) async {
    await tester.enterText(field('code_field'), code);
    await tester.tap(find.byKey(const Key('verify_button')));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'chưa đăng nhập → mở màn Đăng nhập; email sai báo ngay dưới ô, không gọi server',
    (tester) async {
      await openApp(tester);
      expect(find.widgetWithText(AppBar, 'Đăng nhập'), findsOneWidget);
      await sendCode(tester, 'lan@example');
      expect(errorUnder(tester, 'email_field'), 'Email không đúng định dạng');
      expect(
        textOf(tester, 'email_field'),
        'lan@example',
        reason: 'giữ nguyên chữ đã nhập',
      );
      expect(server.requests, isEmpty);
    },
  );

  testWidgets('bấm Gửi mã: khóa nút trong lúc chờ, xong sang bước nhập mã', (
    tester,
  ) async {
    await openApp(tester);
    server.hold = Completer<void>();
    await tester.enterText(field('email_field'), ' Lan@Example.com ');
    await tester.tap(find.byKey(const Key('send_code_button')));
    await tester.pump();
    expect(enabled(tester, 'send_code_button'), isFalse);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    // Bấm thêm lần nữa trong lúc chờ: không gửi thêm.
    await tester.tap(
      find.byKey(const Key('send_code_button')),
      warnIfMissed: false,
    );
    await tester.pump();
    expect(server.to('/auth/otp'), hasLength(1));

    server.hold!.complete();
    await tester.pumpAndSettle();
    expect(jsonDecode(server.to('/auth/otp').single.body), {
      'email': 'Lan@Example.com',
    });
    expect(find.text('Đã gửi mã tới Lan@Example.com'), findsOneWidget);
    expect(find.byKey(const Key('code_field')), findsOneWidget);
  });

  testWidgets(
    'xin mã quá nhiều lần → câu của server ngay dưới ô email, giữ chữ',
    (tester) async {
      await openApp(tester);
      server.rateLimited = true;
      await sendCode(tester, 'lan@example.com');
      expect(
        errorUnder(tester, 'email_field'),
        'Bạn đã xin mã quá 5 lần trong 15 phút, thử lại sau 12 phút nhé.',
      );
      expect(textOf(tester, 'email_field'), 'lan@example.com');
    },
  );

  testWidgets(
    'mất mạng khi gửi mã → "Mất mạng, thử lại", giữ chữ, bấm lại được',
    (tester) async {
      await openApp(tester);
      server.offline = true;
      await sendCode(tester, 'lan@example.com');
      expect(find.byKey(const Key('login_error')), findsOneWidget);
      expect(find.text('Mất mạng, thử lại'), findsOneWidget);
      expect(textOf(tester, 'email_field'), 'lan@example.com');
      expect(enabled(tester, 'send_code_button'), isTrue);

      server.offline = false;
      await tester.tap(find.byKey(const Key('send_code_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('code_field')), findsOneWidget);
      expect(find.byKey(const Key('login_error')), findsNothing);
    },
  );

  testWidgets(
    'mã sai / mã hết hạn → câu của server dưới ô mã, giữ mã đã nhập',
    (tester) async {
      await openApp(tester);
      await sendCode(tester, 'lan@example.com');

      await enterCode(tester, '12345');
      expect(errorUnder(tester, 'code_field'), 'Mã gồm đúng 6 chữ số');
      expect(server.to('/auth/otp/verify'), isEmpty);

      await enterCode(tester, '000000');
      expect(
        errorUnder(tester, 'code_field'),
        'Mã không đúng, bạn còn 4 lần thử.',
      );
      expect(textOf(tester, 'code_field'), '000000');

      server.codeExpired = true;
      await enterCode(tester, '123456');
      expect(
        errorUnder(tester, 'code_field'),
        'Mã đã hết hạn, bạn bấm gửi lại mã nhé.',
      );
      expect(textOf(tester, 'code_field'), '123456');
    },
  );

  testWidgets('ô mã chỉ nhận chữ số, tối đa 6', (tester) async {
    await openApp(tester);
    await sendCode(tester, 'lan@example.com');
    await tester.enterText(field('code_field'), '12a3 45678');
    expect(textOf(tester, 'code_field'), '123456');
  });

  testWidgets('Gửi lại mã và Đổi email', (tester) async {
    await openApp(tester);
    await sendCode(tester, 'lan@example.com');
    await tester.tap(find.byKey(const Key('resend_button')));
    await tester.pumpAndSettle();
    expect(server.to('/auth/otp'), hasLength(2));
    expect(find.text('Đã gửi lại mã tới lan@example.com'), findsOneWidget);

    await tester.tap(find.byKey(const Key('change_email_button')));
    await tester.pumpAndSettle();
    expect(
      textOf(tester, 'email_field'),
      'lan@example.com',
      reason: 'về bước 1, giữ email để sửa',
    );
  });

  testWidgets(
    'mã đúng → cất phiên trên máy, mở Trang chủ, lần gọi sau kèm vé',
    (tester) async {
      await openApp(tester);
      await sendCode(tester, 'lan@example.com');
      await enterCode(tester, '123456');

      expect(find.byKey(const Key('tab_home')), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Trang chủ'), findsOneWidget);
      expect(store.session?.accessToken, 'access-new-1');
      expect(store.session?.refreshToken, 'refresh-new-1');
      expect(store.session?.user.email, 'lan@example.com');
      expect(
        server.to('/health').last.headers['authorization'],
        'Bearer access-new-1',
      );
      expect(find.text('Máy chủ trả về: ok'), findsOneWidget);
    },
  );

  testWidgets('mở lại app khi đã cất phiên → vào thẳng Trang chủ', (
    tester,
  ) async {
    await openApp(tester, session: sampleSession());
    expect(find.byKey(const Key('tab_home')), findsOneWidget);
    expect(find.byKey(const Key('email_field')), findsNothing);
    expect(
      server.to('/health').single.headers['authorization'],
      'Bearer access-1',
    );
  });

  testWidgets(
    'Hồ sơ: hiện email; Đăng xuất → thu hồi vé dài, xóa phiên, về Đăng nhập',
    (tester) async {
      await openApp(tester, session: sampleSession());
      await tester.tap(find.byKey(const Key('tab_profile')));
      await tester.pumpAndSettle();
      expect(find.text('lan@example.com'), findsOneWidget);

      await tester.tap(find.byKey(const Key('logout_button')));
      await tester.pumpAndSettle();
      expect(jsonDecode(server.to('/auth/logout').single.body), {
        'refresh_token': 'refresh-1',
      });
      expect(store.session, isNull);
      expect(find.byKey(const Key('email_field')), findsOneWidget);
    },
  );

  testWidgets('Đăng xuất lúc mất mạng → vẫn xóa phiên trên máy, về Đăng nhập', (
    tester,
  ) async {
    await openApp(tester, session: sampleSession());
    await tester.tap(find.byKey(const Key('tab_profile')));
    await tester.pumpAndSettle();
    server.offline = true;
    await tester.tap(find.byKey(const Key('logout_button')));
    await tester.pumpAndSettle();
    expect(store.session, isNull);
    expect(find.byKey(const Key('email_field')), findsOneWidget);
  });

  testWidgets(
    'mở app khi vé ngắn đã quá giờ và vé dài bị server từ chối → về màn Đăng nhập',
    (tester) async {
      usePhoneSize(tester);
      server = FakeAuthServer(); // không nhận phiên nào
      // Thực đơn không cần vé, nên chỉ khi vé ngắn đã quá giờ trên máy app mới đổi vé ngay lúc mở.
      store = MemorySessionStore(
        sampleSession(
          expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
        ),
      );
      await tester.pumpWidget(
        CaPheGoApp(httpClient: server.client, sessionStore: store),
      );
      await tester.pumpAndSettle();
      expect(server.requests.first.url.path, '/api/v1/auth/refresh');
      expect(store.session, isNull);
      expect(find.byKey(const Key('email_field')), findsOneWidget);
    },
  );

  testWidgets(
    'phiên hết khi đang ở màn phụ → đóng màn phụ, về thẳng Đăng nhập',
    (tester) async {
      usePhoneSize(tester);
      server = FakeAuthServer()..accept(sampleSession());
      store = MemorySessionStore(sampleSession());
      final api = ApiClient(httpClient: server.client, store: store);
      await tester.pumpWidget(CaPheGoApp(api: api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tab_profile')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('dev_open_cart')),
        100,
      );
      await tester.tap(find.byKey(const Key('dev_open_cart')));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Giỏ hàng'), findsOneWidget);

      server
        ..validAccess.clear()
        ..validRefresh.clear();
      await expectLater(api.get('/health'), throwsA(isA<ApiException>()));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Giỏ hàng'), findsNothing);
      expect(find.byKey(const Key('email_field')), findsOneWidget);
    },
  );
}
