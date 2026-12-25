// Thông báo đẩy ở app: đăng ký mã điện thoại sau khi đăng nhập (việc 25), xóa khi Đăng xuất (việc 26).
// Bộ lấy mã là bộ giả (không gọi Firebase thật), máy chủ là FakeAuthServer.
import 'dart:async';

import 'package:caphe_go/api_client.dart';
import 'package:caphe_go/auth_controller.dart';
import 'package:caphe_go/main.dart';
import 'package:caphe_go/push_firebase.dart';
import 'package:caphe_go/push_tokens.dart';
import 'package:caphe_go/screens/order_tracking_screen.dart';
import 'package:caphe_go/session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

class FakePushTokenSource implements PushTokenSource {
  FakePushTokenSource({
    this.token = 'ma-dien-thoai:APA91b_1',
    this.fail = false,
  });

  String? token;
  bool fail;

  /// Khách bấm "Cho phép" (true) hay "Không cho phép" (false) ở hộp hỏi quyền.
  bool allow = true;
  final refresh = StreamController<String>.broadcast();
  final opened = StreamController<String>.broadcast();

  /// Mã đơn của thông báo đã mở app lúc app đóng hẳn.
  String? initialOrder;

  /// Số lần hỏi quyền hiện thông báo.
  int asked = 0;

  @override
  String get platform => 'android';

  @override
  Future<bool> requestPermission() async {
    asked++;
    if (fail) throw Exception('Firebase chưa sẵn sàng');
    return allow;
  }

  @override
  Future<String?> getToken() async => token;

  @override
  Stream<String> get onTokenRefresh => refresh.stream;

  @override
  Stream<String> get openedOrders => opened.stream;

  @override
  Future<String?> initialOpenedOrder() async => initialOrder;
}

class _SlowSource implements PushTokenSource {
  _SlowSource(this.token);

  final Future<String?> token;

  @override
  String get platform => 'android';

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<String?> getToken() => token;

  @override
  Stream<String> get onTokenRefresh => const Stream.empty();

  @override
  Stream<String> get openedOrders => const Stream.empty();

  @override
  Future<String?> initialOpenedOrder() async => null;
}

void main() {
  late FakeAuthServer server;
  late FakePushTokenSource source;

  setUp(() {
    server = FakeAuthServer();
    source = FakePushTokenSource();
  });

  AuthController controller(Session? session) {
    if (session != null) server.accept(session);
    return AuthController(
      ApiClient(httpClient: server.client, store: MemorySessionStore(session)),
      pushSource: source,
    );
  }

  // Chờ các việc chạy nền (đăng ký mã) xong.
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('nhập mã đúng → đăng ký mã điện thoại (việc 25) kèm nền tảng', () async {
    final auth = controller(null);
    await auth.restore();
    await auth.verifyCode('lan@example.com', '123456');
    await settle();
    expect(server.pushTokens, {'ma-dien-thoai:APA91b_1': 'android'});
    expect(auth.push!.token, 'ma-dien-thoai:APA91b_1');
  });

  test('mở app đã đăng nhập sẵn → cũng đăng ký mã', () async {
    final auth = controller(sampleSession());
    await auth.restore();
    await settle();
    expect(server.pushTokens.keys, ['ma-dien-thoai:APA91b_1']);
  });

  test('Firebase cấp mã mới → đăng ký mã mới', () async {
    final auth = controller(sampleSession());
    await auth.restore();
    await settle();
    source.refresh.add('ma-moi:APA91b_2');
    await settle();
    await settle();
    expect(server.pushTokens.containsKey('ma-moi:APA91b_2'), isTrue);
    expect(auth.push!.token, 'ma-moi:APA91b_2');
  });

  test('Đăng xuất → xóa mã (việc 26) TRƯỚC khi thu hồi vé (việc 4)', () async {
    final auth = controller(sampleSession());
    await auth.restore();
    await settle();
    await auth.logout();
    expect(server.pushTokens, isEmpty);
    final paths = server.requests
        .map((r) => '${r.method} ${r.url.path}')
        .toList();
    final remove = paths.indexWhere(
      (p) => p.startsWith('DELETE /api/v1/me/push-tokens/'),
    );
    final logout = paths.indexOf('POST /api/v1/auth/logout');
    expect(remove, isNonNegative);
    expect(remove, lessThan(logout));
    // Mã có dấu ":" được mã hóa URL, server giải ra đúng mã.
    expect(
      paths[remove],
      'DELETE /api/v1/me/push-tokens/ma-dien-thoai%3AAPA91b_1',
    );
    expect(auth.status, AuthStatus.signedOut);
  });

  test('Đăng xuất lúc việc 26 lỗi (server 500) → vẫn đăng xuất', () async {
    final auth = controller(sampleSession());
    await auth.restore();
    await settle();
    server.failing.add('/me/push-tokens/ma-dien-thoai%3AAPA91b_1');
    server.failing.add('/me/push-tokens/ma-dien-thoai:APA91b_1');
    await auth.logout();
    expect(auth.status, AuthStatus.signedOut);
    expect(server.to('/auth/logout'), hasLength(1));
  });

  test('bấm Đăng xuất khi Firebase chưa trả mã → không đăng ký mã sau khi đã đăng xuất', () async {
    final slow = Completer<String?>();
    server.accept(sampleSession());
    final auth = AuthController(
      ApiClient(
        httpClient: server.client,
        store: MemorySessionStore(sampleSession()),
      ),
      pushSource: _SlowSource(slow.future),
    );
    await auth.restore();
    await auth.logout();
    slow.complete('ma-den-muon:APA91b_9');
    await settle();
    await settle();
    expect(server.pushTokens, isEmpty);
    expect(auth.push!.token, isNull);
  });

  test(
    'nhân viên / chủ quán → không đăng ký mã, không hỏi quyền thông báo',
    () async {
      final auth = controller(sampleSession(role: 'staff'));
      await auth.restore();
      await settle();
      expect(source.asked, 0);
      expect(server.to('/me/push-tokens'), isEmpty);
      await auth.logout();
      expect(
        server.requests.where((r) => r.url.path.contains('push-tokens')),
        isEmpty,
      );
    },
  );

  test('khách từ chối thông báo / Firebase lỗi → không đăng ký, app vẫn đăng nhập bình thường', () async {
    source.fail = true;
    final auth = controller(sampleSession());
    await auth.restore();
    await settle();
    expect(auth.status, AuthStatus.signedIn);
    expect(server.pushTokens, isEmpty);
    await auth.logout();
    expect(auth.status, AuthStatus.signedOut);
    expect(
      server.requests.where((r) => r.url.path.contains('push-tokens')),
      isEmpty,
    );
  });

  test('xóa tài khoản → không gọi việc 26 (server đã tự xóa mã), không đăng ký lại', () async {
    final auth = controller(sampleSession());
    await auth.restore();
    await settle();
    await auth.deleteAccount();
    expect(
      server.requests.where(
        (r) => r.method == 'DELETE' && r.url.path.contains('push-tokens'),
      ),
      isEmpty,
    );
    expect(auth.push!.token, isNull);
    source.refresh.add('ma-moi:APA91b_3');
    await settle();
    expect(server.pushTokens.containsKey('ma-moi:APA91b_3'), isFalse);
  });

  testWidgets('bấm nút Đăng xuất ở Hồ sơ → app xóa mã điện thoại ở server', (
    tester,
  ) async {
    usePhoneSize(tester);
    final store = MemorySessionStore(sampleSession());
    server.accept(sampleSession());
    await tester.pumpWidget(
      CaPheGoApp(
        httpClient: server.client,
        sessionStore: store,
        pushTokenSource: source,
      ),
    );
    await tester.pumpAndSettle();
    expect(server.pushTokens.keys, ['ma-dien-thoai:APA91b_1']);

    await tester.tap(find.byKey(const Key('tab_profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('logout_button')));
    await tester.pumpAndSettle();

    expect(server.pushTokens, isEmpty);
    expect(find.byKey(const Key('email_field')), findsOneWidget);
  });

  test('app đang mở nhận thông báo "đơn sẵn sàng" → hiện thông báo, bấm vào mở đúng đơn', () {
    final notice = foregroundNoticeFor(
      title: 'CàPhê Go',
      body: 'Đơn CPG-0042 của bạn đã sẵn sàng',
      data: {'type': 'order_ready', 'order_code': 'CPG-0042'},
    )!;
    expect(notice.title, 'CàPhê Go');
    expect(notice.body, 'Đơn CPG-0042 của bạn đã sẵn sàng');
    expect(notice.orderCode, 'CPG-0042');
    expect(notice.id, isNonNegative);
    // Cùng đơn → cùng số (thay thông báo cũ, không chồng thêm); đơn khác → số khác.
    final again = foregroundNoticeFor(
      data: {'type': 'order_ready', 'order_code': 'CPG-0042'},
    )!;
    final other = foregroundNoticeFor(
      data: {'type': 'order_ready', 'order_code': 'CPG-0043'},
    )!;
    expect(again.id, notice.id);
    expect(other.id, isNot(notice.id));
  });

  test('thiếu tiêu đề / nội dung → dùng câu mặc định; thông báo loại khác → không hiện', () {
    final notice = foregroundNoticeFor(
      data: {'type': 'order_ready', 'order_code': 'CPG-0007'},
    )!;
    expect(notice.title, 'CàPhê Go');
    expect(notice.body, 'Đơn CPG-0007 của bạn đã sẵn sàng');
    expect(
      foregroundNoticeFor(title: 'Khuyến mãi', data: {'type': 'promo'}),
      isNull,
    );
  });

  test('đọc mã đơn từ thông báo: chỉ loại "order_ready" có mã đơn', () {
    expect(
      orderCodeFromPushData({'type': 'order_ready', 'order_code': 'CPG-0042'}),
      'CPG-0042',
    );
    expect(
      orderCodeFromPushData({'type': 'promo', 'order_code': 'CPG-1'}),
      isNull,
    );
    expect(orderCodeFromPushData({'type': 'order_ready'}), isNull);
    expect(
      orderCodeFromPushData({'type': 'order_ready', 'order_code': ''}),
      isNull,
    );
    expect(orderCodeFromPushData({}), isNull);
  });

  test(
    'khách bấm "Không cho phép" → không lấy mã, không đăng ký, báo app để nhắc',
    () async {
      source.allow = false;
      final auth = controller(sampleSession());
      var denied = 0;
      auth.push!.onPermissionDenied = () => denied++;
      await auth.restore();
      await settle();
      expect(source.asked, 1);
      expect(denied, 1);
      expect(server.pushTokens, isEmpty);
      expect(auth.status, AuthStatus.signedIn);
    },
  );

  group('trên app', () {
    Future<MemorySessionStore> openApp(
      WidgetTester tester, {
      Session? session,
      PushHintStore? hints,
    }) async {
      usePhoneSize(tester);
      final store = MemorySessionStore(session);
      if (session != null) server.accept(session);
      await tester.pumpWidget(
        CaPheGoApp(
          httpClient: server.client,
          sessionStore: store,
          pushTokenSource: source,
          pushHintStore: hints ?? MemoryPushHintStore(),
        ),
      );
      await tester.pumpAndSettle();
      return store;
    }

    testWidgets(
      'từ chối quyền → nhắc nhẹ một lần; mở lại app không nhắc nữa, app vẫn dùng được',
      (tester) async {
        source.allow = false;
        final hints = MemoryPushHintStore();
        await openApp(tester, session: sampleSession(), hints: hints);
        expect(find.byKey(const Key('push_denied_hint')), findsOneWidget);
        expect(find.textContaining('Bạn đã tắt thông báo'), findsOneWidget);
        expect(find.byKey(const Key('tab_home')), findsOneWidget);
        expect(hints.shown, isTrue);

        // Mở lại app (cùng chỗ nhớ): không nhắc lại.
        await tester.pumpWidget(const SizedBox());
        await openApp(tester, session: sampleSession(), hints: hints);
        expect(find.byKey(const Key('push_denied_hint')), findsNothing);
        expect(find.byKey(const Key('tab_home')), findsOneWidget);
      },
    );

    testWidgets('cho phép → không nhắc gì', (tester) async {
      await openApp(tester, session: sampleSession());
      expect(find.byKey(const Key('push_denied_hint')), findsNothing);
      expect(server.pushTokens, isNotEmpty);
    });

    testWidgets(
      'app chạy nền, khách bấm thông báo → mở màn Theo dõi đơn của đúng đơn',
      (tester) async {
        server.ordersByCode['CPG-0042'] = sampleOrder(
          code: 'CPG-0042',
          status: 'ready',
        );
        await openApp(tester, session: sampleSession());
        source.opened.add('CPG-0042');
        await tester.pumpAndSettle();
        expect(find.text(OrderTrackingScreen.title), findsWidgets);
        expect(find.textContaining('CPG-0042'), findsWidgets);
        expect(server.to('/orders/CPG-0042'), isNotEmpty);
      },
    );

    testWidgets(
      'app đóng hẳn, khách bấm thông báo để mở app → vào thẳng Theo dõi đơn',
      (tester) async {
        server.ordersByCode['CPG-0043'] = sampleOrder(
          code: 'CPG-0043',
          status: 'ready',
        );
        source.initialOrder = 'CPG-0043';
        await openApp(tester, session: sampleSession());
        expect(find.text(OrderTrackingScreen.title), findsWidgets);
        expect(find.textContaining('CPG-0043'), findsWidgets);
      },
    );

    testWidgets(
      'bấm thông báo khi chưa đăng nhập → không mở đơn (vào màn Đăng nhập)',
      (tester) async {
        source.initialOrder = 'CPG-0044';
        await openApp(tester);
        expect(find.byKey(const Key('email_field')), findsOneWidget);
        expect(find.text(OrderTrackingScreen.title), findsNothing);
        expect(server.to('/orders/CPG-0044'), isEmpty);
      },
    );
  });

  test('thông báo đẩy bật cho Android và iOS, không bật cho máy tính', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final (target, name) in [
      (TargetPlatform.android, 'android'),
      (TargetPlatform.iOS, 'ios'),
    ]) {
      debugDefaultTargetPlatformOverride = target;
      expect(platformPushTokenSource()?.platform, name);
    }
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(platformPushTokenSource(), isNull);
  });
}
