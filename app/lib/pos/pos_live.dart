// Kênh báo tin của quầy: server báo ngay khi có thay đổi (đơn online mới, bàn gọi
// món, bếp làm xong…), các màn đang mở tự tải lại. Đứt thì nối lại sau vài giây;
// trong lúc đó các màn vẫn hỏi định kỳ như cũ.
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api_client.dart';
import 'pos_socket_stub.dart'
    if (dart.library.io) 'pos_socket_io.dart'
    if (dart.library.js_interop) 'pos_socket_web.dart'
    as platform;

/// Mở kênh: gửi [token] rồi gọi [onMessage] mỗi tin, [onClose] khi đứt.
/// Trả về hàm đóng kênh.
typedef PosConnector = void Function() Function(
  Uri url,
  String token, {
  required void Function() onMessage,
  required void Function() onClose,
});

const PosConnector platformPosConnector = platform.connect;

/// Màn nào cần tải lại khi có thay đổi thì nghe cái này.
final posChanges = PosChanges();

class PosChanges extends ChangeNotifier {
  void signal() => notifyListeners();
}

class PosLive {
  PosLive(this.api, this.connector, {this.retry = const Duration(seconds: 3)});
  final ApiClient api;
  final PosConnector connector;
  final Duration retry;

  void Function()? _close;
  Timer? _timer;
  bool _stopped = false;
  bool _refresh = false; // lần nối trước đứt ngay: có thể do vé, đổi vé mới

  Future<void> start() async {
    String? token;
    try {
      token = await api.freshAccessToken(force: _refresh);
    } on ApiException {
      return _later(); // mất mạng
    }
    if (_stopped || token == null) return;
    var heard = false;
    final url = Uri.parse('${api.baseUrl.replaceFirst('http', 'ws')}/pos/live');
    _close = connector(
      url,
      token,
      onMessage: () {
        heard = true;
        _refresh = false;
        posChanges.signal();
      },
      onClose: () {
        // Chưa nghe được gì đã đứt: lần sau đổi vé.
        _refresh = !heard;
        _later();
      },
    );
  }

  void _later() {
    if (_stopped) return;
    _timer?.cancel();
    _timer = Timer(retry, start);
  }

  void stop() {
    _stopped = true;
    _timer?.cancel();
    _close?.call();
  }
}
