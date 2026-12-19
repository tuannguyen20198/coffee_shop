// Dòng trạng thái máy chủ ở Trang chủ (GET /health).
import 'dart:async';

import 'package:caphe_go/config.dart';
import 'package:caphe_go/main.dart';
import 'package:caphe_go/session.dart';
import 'package:caphe_go/theme.dart';
import 'package:caphe_go/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  test('địa chỉ server mặc định, không cần cờ khi chạy', () {
    expect(apiBaseUrl, 'http://localhost:3000/api/v1');
  });

  Future<void> pumpWith(WidgetTester tester, http.Client client) async {
    usePhoneSize(tester);
    await tester.pumpWidget(
      CaPheGoApp(
        httpClient: client,
        sessionStore: MemorySessionStore(sampleSession()),
        themeMode: ThemeMode.light,
      ),
    );
    await tester.pumpAndSettle();
  }

  Text statusText(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('server_status')));

  testWidgets('máy chủ trả ok → chữ xanh "Máy chủ trả về: ok"', (tester) async {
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
    expect(statusText(tester).style?.color, AppColors.light.success);
    expect(find.byKey(const Key('server_retry')), findsNothing);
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
    expect(statusText(tester).style?.color, buildAppTheme().colorScheme.error);

    serverUp = true;
    await tester.tap(find.byKey(const Key('server_retry')));
    await tester.pumpAndSettle();
    expect(statusText(tester).data, 'Máy chủ trả về: ok');
  });

  testWidgets('dòng máy chủ chỉ nằm ở chân màn, không che tiêu đề Trang chủ', (
    tester,
  ) async {
    await pumpWith(tester, MockClient((_) async => http.Response('', 500)));
    expect(find.widgetWithText(AppBar, 'Trang chủ'), findsOneWidget);
    expect(find.byKey(const Key('screen_title')).hitTestable(), findsOneWidget);
    final bar = tester.getRect(find.byType(ServerStatusBar));
    expect(bar.height, lessThan(80));
    expect(
      bar.top,
      greaterThan(tester.getRect(find.byKey(const Key('screen_title'))).bottom),
    );
  });

  testWidgets('mã 500 hoặc JSON sai → coi như chưa kết nối', (tester) async {
    await pumpWith(tester, MockClient((_) async => http.Response('lỗi', 500)));
    expect(statusText(tester).data, 'Chưa kết nối được máy chủ');
    await pumpWith(
      tester,
      MockClient((_) async => http.Response('{"status":"ok"}', 200)),
    );
    expect(statusText(tester).data, 'Chưa kết nối được máy chủ');
  });

  testWidgets('máy chủ không trả lời → hết 5 giây thì báo lỗi', (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(
      CaPheGoApp(
        httpClient: MockClient((_) => Completer<http.Response>().future),
        sessionStore: MemorySessionStore(sampleSession()),
      ),
    );
    await tester.pump(); // đọc phiên đã cất → Trang chủ
    expect(statusText(tester).data, 'Đang kết nối máy chủ…');
    await tester.pump(apiTimeout + const Duration(milliseconds: 1));
    expect(statusText(tester).data, 'Chưa kết nối được máy chủ');
  });
}
