// Xóa tài khoản ở Hồ sơ (UC02, việc 6 DELETE /me) với máy chủ giả.
import 'dart:async';

import 'package:caphe_go/main.dart';
import 'package:caphe_go/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  late FakeAuthServer server;
  late MemorySessionStore store;

  Future<void> openProfile(WidgetTester tester, {Session? session}) async {
    usePhoneSize(tester);
    final s = session ?? sampleSession();
    server = FakeAuthServer()..accept(s);
    store = MemorySessionStore(s);
    await tester.pumpWidget(
      CaPheGoApp(httpClient: server.client, sessionStore: store),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab_profile')));
    await tester.pumpAndSettle();
  }

  Iterable<String> deleteCalls() =>
      server.requests.where((r) => r.method == 'DELETE').map((r) => r.url.path);

  Future<void> deleteAndConfirm(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('delete_account_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_dialog_yes')));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'hỏi lại, nói rõ không hoàn tác được; bấm "Không" thì không gì thay đổi',
    (tester) async {
      await openProfile(tester);
      await tester.tap(find.byKey(const Key('delete_account_button')));
      await tester.pumpAndSettle();
      expect(find.text('Xóa tài khoản?'), findsOneWidget);
      expect(
        find.textContaining('lan@example.com sẽ bị xóa và không lấy lại được'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('delete_dialog_no')));
      await tester.pumpAndSettle();
      expect(deleteCalls(), isEmpty);
      expect(store.session, isNotNull);
      expect(find.byKey(const Key('profile_email')), findsOneWidget);
    },
  );

  testWidgets(
    'xác nhận: gọi DELETE /me kèm vé, xóa phiên trên máy, về Đăng nhập',
    (tester) async {
      await openProfile(tester);
      await deleteAndConfirm(tester);

      expect(deleteCalls(), ['/api/v1/me']);
      expect(
        server.to('/me').single.headers['authorization'],
        'Bearer access-1',
      );
      expect(server.accountDeleted, isTrue);
      expect(store.session, isNull);
      expect(find.byKey(const Key('email_field')), findsOneWidget);
      expect(find.text('Đã xóa tài khoản'), findsOneWidget);
      expect(find.byKey(const Key('tab_profile')), findsNothing);
    },
  );

  testWidgets('mất mạng: báo mất mạng, vẫn đăng nhập; bấm lại thì xóa được', (
    tester,
  ) async {
    await openProfile(tester);
    server.offline = true;
    await deleteAndConfirm(tester);
    expect(
      find.text('Mất mạng, tài khoản vẫn còn. Bấm lại để thử.'),
      findsOneWidget,
    );
    expect(store.session, isNotNull);
    expect(find.byKey(const Key('profile_email')), findsOneWidget);

    server.offline = false;
    await deleteAndConfirm(tester);
    expect(server.accountDeleted, isTrue);
    expect(find.byKey(const Key('email_field')), findsOneWidget);
  });

  testWidgets(
    'server đã xóa nhưng câu trả lời bị mất: bấm lại vẫn về Đăng nhập '
    '(vé đã bị hủy)',
    (tester) async {
      await openProfile(tester);
      server.dropDeleteResponse = true;
      await deleteAndConfirm(tester);
      expect(
        find.text('Mất mạng, tài khoản vẫn còn. Bấm lại để thử.'),
        findsOneWidget,
      );

      await deleteAndConfirm(tester);
      expect(store.session, isNull);
      expect(find.byKey(const Key('email_field')), findsOneWidget);
    },
  );

  testWidgets(
    'server chặn (còn đơn chưa nhận): hiện câu của server, vẫn đăng nhập',
    (tester) async {
      await openProfile(tester);
      server.blockDelete = true;
      await deleteAndConfirm(tester);
      expect(
        find.text('Bạn còn đơn chưa nhận, nhận xong rồi xóa tài khoản nhé.'),
        findsOneWidget,
      );
      expect(store.session, isNotNull);
    },
  );

  testWidgets('khóa nút trong lúc chờ: cả Xóa tài khoản lẫn Đăng xuất', (
    tester,
  ) async {
    await openProfile(tester);
    server.hold = Completer<void>();
    await tester.tap(find.byKey(const Key('delete_account_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_dialog_yes')));
    await tester.pump();
    await tester.pump();

    expect(
      tester
          .widget<ButtonStyleButton>(
            find.byKey(const Key('delete_account_button')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<ButtonStyleButton>(find.byKey(const Key('logout_button')))
          .onPressed,
      isNull,
    );
    server.hold!.complete();
    server.hold = null;
    await tester.pumpAndSettle();
    expect(deleteCalls().length, 1);
  });

  testWidgets('nhân viên không có nút Xóa tài khoản (việc 6 chỉ cho khách)', (
    tester,
  ) async {
    await openProfile(
      tester,
      session: Session(
        accessToken: 'access-staff',
        accessExpiresAt: DateTime.now().add(const Duration(minutes: 15)),
        refreshToken: 'refresh-staff',
        user: const SessionUser(id: 2, email: 'nv@example.com', role: 'staff'),
      ),
    );
    expect(find.byKey(const Key('logout_button')), findsOneWidget);
    expect(find.byKey(const Key('delete_account_button')), findsNothing);
  });
}
