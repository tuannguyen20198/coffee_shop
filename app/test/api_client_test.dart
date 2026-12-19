// Bộ gọi server: kèm vé, tự đổi vé khi hết hạn, đổi vé một lần một lúc, lỗi tiếng Việt từ server.
import 'package:caphe_go/api_client.dart';
import 'package:caphe_go/session.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late FakeAuthServer server;
  late MemorySessionStore store;
  late ApiClient api;
  var expiredCalls = 0;

  Future<void> setUpWith(Session? session) async {
    server = FakeAuthServer();
    if (session != null) server.accept(session);
    store = MemorySessionStore(session);
    api = ApiClient(httpClient: server.client, store: store)
      ..onSessionExpired = () => expiredCalls++;
    await api.restoreSession();
  }

  setUp(() => expiredCalls = 0);

  test(
    'đang đăng nhập: mọi lần gọi đều kèm Authorization: Bearer <vé ngắn>',
    () async {
      await setUpWith(sampleSession());
      await api.get('/health');
      await api.get('/health');
      expect(server.requests.map((r) => r.headers['authorization']), [
        'Bearer access-1',
        'Bearer access-1',
      ]);
    },
  );

  test('chưa đăng nhập: không kèm vé', () async {
    await setUpWith(null);
    await api.get('/health');
    expect(
      server.requests.single.headers.containsKey('authorization'),
      isFalse,
    );
  });

  test('server báo 401 → đổi vé bằng vé dài → gọi lại một lần với vé mới, cất vé mới', () async {
    await setUpWith(sampleSession());
    server.validAccess.clear(); // vé ngắn bị server từ chối

    expect(await api.get('/health'), {'status': 'ok'});
    expect(server.requests.map((r) => '${r.method} ${r.url.path}'), [
      'GET /api/v1/health',
      'POST /api/v1/auth/refresh',
      'GET /api/v1/health',
    ]);
    expect(
      server.to('/auth/refresh').single.body,
      '{"refresh_token":"refresh-1"}',
    );
    expect(
      server.requests.last.headers['authorization'],
      'Bearer access-new-1',
    );
    expect(store.session?.accessToken, 'access-new-1');
    expect(store.session?.refreshToken, 'refresh-new-1');
    expect(
      store.session?.user.email,
      'lan@example.com',
      reason: 'giữ người dùng',
    );
  });

  test(
    'vé ngắn đã quá giờ trên máy → đổi vé trước khi gọi, không gửi vé hết hạn',
    () async {
      await setUpWith(
        sampleSession(
          expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
        ),
      );
      await api.get('/health');
      expect(server.requests.map((r) => r.url.path), [
        '/api/v1/auth/refresh',
        '/api/v1/health',
      ]);
      expect(
        server.requests.last.headers['authorization'],
        'Bearer access-new-1',
      );
    },
  );

  test('ba lần gọi cùng lúc khi vé hết hạn → chỉ đổi vé MỘT lần', () async {
    await setUpWith(
      sampleSession(
        expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
      ),
    );
    await Future.wait([
      api.get('/health'),
      api.get('/health'),
      api.get('/health'),
    ]);
    expect(server.to('/auth/refresh'), hasLength(1));
    expect(
      server.to('/health').map((r) => r.headers['authorization']),
      everyElement('Bearer access-new-1'),
    );
  });

  test(
    'vé dài cũng bị từ chối → xóa phiên trên máy, báo phiên hết, ném lỗi 401',
    () async {
      await setUpWith(sampleSession());
      server
        ..validAccess.clear()
        ..validRefresh.clear();
      await expectLater(
        api.get('/health'),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 401)),
      );
      expect(store.session, isNull);
      expect(api.session, isNull);
      expect(expiredCalls, 1);
    },
  );

  test(
    'mất mạng → "Mất mạng, thử lại"; đổi vé lỗi mạng thì vẫn giữ phiên',
    () async {
      await setUpWith(
        sampleSession(
          expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
        ),
      );
      server.offline = true;
      await expectLater(
        api.get('/health'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Mất mạng, thử lại',
          ),
        ),
      );
      expect(store.session?.refreshToken, 'refresh-1');
      expect(expiredCalls, 0);
    },
  );

  test('lỗi server: giữ nguyên code và câu tiếng Việt của server', () async {
    await setUpWith(null);
    await expectLater(
      api.send(
        'POST',
        '/auth/otp/verify',
        body: {'email': 'a@b.vn', 'code': '000000'},
        withSession: false,
      ),
      throwsA(
        isA<ApiException>()
            .having((e) => e.code, 'code', 'OTP_WRONG')
            .having(
              (e) => e.message,
              'message',
              'Mã không đúng, bạn còn 4 lần thử.',
            ),
      ),
    );
  });

  test(
    'phiên cất trên máy: đọc lại được; dữ liệu hỏng thì coi như chưa đăng nhập',
    () {
      final s = sampleSession();
      final back = Session.decode(s.encode())!;
      expect(back.accessToken, s.accessToken);
      expect(back.refreshToken, s.refreshToken);
      expect(back.accessExpiresAt, s.accessExpiresAt);
      expect(back.user.email, s.user.email);
      expect(Session.decode('không phải json'), isNull);
      expect(Session.decode('{"access_token":"x"}'), isNull);
      expect(Session.decode(null), isNull);
    },
  );
}
