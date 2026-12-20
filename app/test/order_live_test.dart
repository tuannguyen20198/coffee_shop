// Kênh báo tin trực tiếp ở màn Theo dõi đơn (docs/api.md mục "Báo tin trực tiếp"), với kênh giả.
import 'dart:async';
import 'dart:io';

import 'package:caphe_go/api_client.dart';
import 'package:caphe_go/live_socket.dart';
import 'package:caphe_go/order.dart';
import 'package:caphe_go/order_live.dart';
import 'package:caphe_go/screens/order_tracking_screen.dart';
import 'package:caphe_go/session.dart';
import 'package:caphe_go/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

class FakeLiveSocket implements LiveSocket {
  final controller = StreamController<String>();
  bool closed = false;

  @override
  int? closeCode;

  @override
  Stream<String> get messages => controller.stream;

  void push(String code, String status) => controller.add(
    '{"type":"order_status","data":{"order_code":"$code","status":"$status"}}',
  );

  /// Server đóng kênh (hoặc mạng đứt khi [code] null).
  Future<void> serverClose([int? code]) async {
    closeCode = code;
    await controller.close();
  }

  @override
  Future<void> close() async {
    closed = true;
    if (!controller.isClosed) await controller.close();
  }
}

/// Bộ nối giả: ghi lại mỗi lần nối (địa chỉ, vé); [reject] / [offline] để giả server từ chối / mất mạng.
class FakeLiveConnector {
  final List<({Uri uri, String token})> connects = [];
  final List<FakeLiveSocket> sockets = [];
  int? reject;
  bool offline = false;

  /// Trạng thái gửi ngay khi nối (server gửi trạng thái hiện tại).
  String Function()? snapshot;

  Future<LiveSocket> call(Uri uri, String token) async {
    connects.add((uri: uri, token: token));
    if (offline) throw const SocketException('mất mạng');
    if (reject != null) throw LiveRejected(reject!);
    final socket = FakeLiveSocket();
    sockets.add(socket);
    final status = snapshot?.call();
    if (status != null) {
      scheduleMicrotask(() => socket.push('CPG-0007', status));
    }
    return socket;
  }
}

void main() {
  group('hàm thuần', () {
    test('địa chỉ kênh suy từ địa chỉ API', () {
      expect(
        orderLiveUri('http://localhost:3000/api/v1', 'CPG-0007').toString(),
        'ws://localhost:3000/api/v1/orders/CPG-0007/live',
      );
      expect(
        orderLiveUri('https://quan.vn/api/v1', 'CPG-0007').toString(),
        'wss://quan.vn/api/v1/orders/CPG-0007/live',
      );
    });

    test('đọc tin: chỉ order_status của đúng đơn', () {
      String msg(String code, String status, [String type = 'order_status']) =>
          '{"type":"$type","data":{"order_code":"$code","status":"$status"}}';
      expect(
        parseLiveMessage(msg('CPG-0007', 'ready'), 'CPG-0007'),
        OrderStatus.ready,
      );
      expect(parseLiveMessage(msg('CPG-0008', 'ready'), 'CPG-0007'), isNull);
      expect(
        parseLiveMessage(msg('CPG-0007', 'ready', 'khac'), 'CPG-0007'),
        isNull,
      );
      expect(parseLiveMessage(msg('CPG-0007', 'la'), 'CPG-0007'), isNull);
      expect(parseLiveMessage('không phải json', 'CPG-0007'), isNull);
    });

    test('chờ nối lại tăng dần, tối đa 30 giây', () {
      expect(
        [for (var i = 1; i <= 7; i++) liveBackoff(i).inSeconds],
        [1, 2, 4, 8, 16, 30, 30],
      );
    });
  });

  group('màn Theo dõi đơn', () {
    late FakeAuthServer server;
    late FakeLiveConnector live;
    final navigator = GlobalKey<NavigatorState>();

    Future<void> open(WidgetTester tester, {String status = 'placed'}) async {
      usePhoneSize(tester);
      server = FakeAuthServer()..accept(sampleSession());
      server.ordersByCode['CPG-0007'] = sampleOrder(status: status);
      live = FakeLiveConnector()
        ..snapshot = () =>
            server.ordersByCode['CPG-0007']!['status']! as String;
      final api = ApiClient(
        httpClient: server.client,
        store: MemorySessionStore(sampleSession()),
        liveConnector: live.call,
      );
      await api.restoreSession();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          theme: buildAppTheme(Brightness.light),
          home: const Scaffold(body: Text('Trang chủ giả')),
        ),
      );
      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) =>
                OrderTrackingScreen(api: api, orderCode: 'CPG-0007'),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    /// Bước đang ở (chip có chữ đậm).
    String currentStep(WidgetTester tester) {
      for (final s in OrderStatus.values) {
        final f = find.byKey(Key('status_${s.code}'));
        if (f.evaluate().isEmpty) continue;
        final label = tester.widget<Chip>(f).label as Text;
        if (label.style?.fontWeight == FontWeight.w700) return s.code;
      }
      return '';
    }

    String liveText(WidgetTester tester) => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(const Key('order_live')),
            matching: find.byType(Text),
          ),
        )
        .data!;

    int orderFetches() =>
        server.to('/orders/CPG-0007').where((r) => r.method == 'GET').length;

    Future<void> leave(WidgetTester tester) async {
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
    }

    testWidgets(
      'nối kênh bằng vé ngắn; quán đổi trạng thái thì màn tự cập nhật',
      (tester) async {
        await open(tester);
        expect(live.connects, hasLength(1));
        expect(
          live.connects.single.uri.toString(),
          'ws://localhost:3000/api/v1/orders/CPG-0007/live',
        );
        expect(live.connects.single.token, 'access-1');
        expect(liveText(tester), 'Tự cập nhật khi quán đổi trạng thái');
        // Tin đầu (trạng thái hiện tại) giống đang hiện: không tải lại.
        expect(orderFetches(), 1);

        // Nhân viên bắt đầu pha. Giữ câu trả lời việc 11 lại: trạng thái vẫn phải đổi ngay theo tin.
        server.ordersByCode['CPG-0007'] = sampleOrder(status: 'preparing');
        server.hold = Completer<void>();
        live.sockets.last.push('CPG-0007', 'preparing');
        await tester.pump();
        await tester.pump();
        expect(
          currentStep(tester),
          'preparing',
          reason: 'đổi ngay, chưa chờ tải lại',
        );
        server.hold!.complete();
        server.hold = null;
        await tester.pumpAndSettle();
        expect(orderFetches(), 2);
        expect(currentStep(tester), 'preparing');
        expect(find.byKey(const Key('cancel_order_button')), findsNothing);

        await leave(tester);
        expect(
          live.sockets.last.closed,
          isTrue,
          reason: 'rời màn thì đóng kênh',
        );
      },
    );

    testWidgets(
      'mất kết nối: báo một dòng, chờ rồi nối lại và nhận trạng thái mới',
      (tester) async {
        await open(tester);
        live.offline = true;
        await live.sockets.last.serverClose(); // mạng đứt
        await tester.pump();
        expect(liveText(tester), 'Mất kết nối, đang nối lại…');

        // Lần nối lại sau 1 giây cũng hỏng; lần sau nữa chờ 2 giây.
        await tester.pump(const Duration(seconds: 1));
        expect(live.connects, hasLength(2));
        await tester.pump(const Duration(seconds: 1));
        expect(live.connects, hasLength(2));

        // Trong lúc mất kết nối, quán pha xong.
        server.ordersByCode['CPG-0007'] = sampleOrder(status: 'ready');
        live.offline = false;
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(live.connects, hasLength(3));
        expect(liveText(tester), 'Tự cập nhật khi quán đổi trạng thái');
        expect(currentStep(tester), 'ready');
        await leave(tester);
      },
    );

    testWidgets('server đóng kênh 4401 (vé hết hạn): đổi vé rồi nối lại ngay', (
      tester,
    ) async {
      await open(tester);
      await live.sockets.last.serverClose(liveCloseTokenExpired);
      await tester.pumpAndSettle();
      expect(server.to('/auth/refresh'), hasLength(1));
      expect(live.connects, hasLength(2));
      expect(live.connects.last.token, isNot('access-1'));
      expect(liveText(tester), 'Tự cập nhật khi quán đổi trạng thái');
      await leave(tester);
    });

    testWidgets('bắt tay bị 401: đổi vé, thử lại một lần', (tester) async {
      await open(tester);
      live.reject = 401;
      await live.sockets.last.serverClose();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      // Lần 2 bị 401 → đổi vé → lần 3 vẫn 401 → chờ (không đổi vé mãi).
      expect(live.connects, hasLength(3));
      expect(server.to('/auth/refresh'), hasLength(1));
      expect(liveText(tester), 'Mất kết nối, đang nối lại…');
      await leave(tester);
    });

    testWidgets('server báo 404: thôi nối, không hiện dòng tự cập nhật', (
      tester,
    ) async {
      await open(tester);
      live.reject = 404;
      await live.sockets.last.serverClose();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(live.connects, hasLength(2));
      expect(find.byKey(const Key('order_live')), findsNothing);
      await tester.pump(const Duration(minutes: 2));
      expect(live.connects, hasLength(2), reason: 'không nối lại nữa');
      expect(currentStep(tester), 'placed', reason: 'màn vẫn hiện đơn');
      await leave(tester);
    });

    testWidgets('đơn đã nhận: tải lại, đóng kênh, ẩn dòng tự cập nhật', (
      tester,
    ) async {
      await open(tester, status: 'ready');
      server.ordersByCode['CPG-0007'] = sampleOrder(status: 'picked_up');
      live.sockets.last.push('CPG-0007', 'picked_up');
      await tester.pumpAndSettle();
      expect(currentStep(tester), 'picked_up');
      expect(live.sockets.last.closed, isTrue);
      expect(find.byKey(const Key('order_live')), findsNothing);
      await tester.pump(const Duration(minutes: 1));
      expect(live.connects, hasLength(1));
      await leave(tester);
    });

    testWidgets(
      'không có bộ nối (bản web, test cũ): không có dòng tự cập nhật',
      (tester) async {
        usePhoneSize(tester);
        final fake = FakeAuthServer()..accept(sampleSession());
        fake.ordersByCode['CPG-0007'] = sampleOrder();
        final api = ApiClient(
          httpClient: fake.client,
          store: MemorySessionStore(sampleSession()),
        );
        await api.restoreSession();
        await tester.pumpWidget(
          themed(OrderTrackingScreen(api: api, orderCode: 'CPG-0007')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('order_code')), findsOneWidget);
        expect(find.byKey(const Key('order_live')), findsNothing);
      },
    );
  });
}
