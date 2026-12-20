// Bản iOS / Android / macOS: dùng WebSocket có sẵn của dart:io (không thêm gói).
import 'dart:async';
import 'dart:io';

import 'config.dart';
import 'live_socket.dart';

// ignore: unnecessary_nullable_for_final_variable_declarations — cùng kiểu với bản web (null).
const LiveConnector? platformLiveConnector = _connect;

Future<LiveSocket> _connect(Uri uri, String accessToken) async {
  try {
    final socket = await WebSocket.connect(
      uri.toString(),
      headers: {'authorization': 'Bearer $accessToken'},
    ).timeout(apiTimeout);
    return _IoLiveSocket(socket);
  } on WebSocketException catch (e) {
    final status = e.httpStatusCode;
    if (status != null) throw LiveRejected(status);
    rethrow;
  }
}

class _IoLiveSocket implements LiveSocket {
  _IoLiveSocket(this._socket) {
    // Dò kết nối chết từ phía app nữa (server cũng ping mỗi 30 giây).
    _socket.pingInterval = const Duration(seconds: 30);
  }

  final WebSocket _socket;

  @override
  late final Stream<String> messages = _socket
      .where((m) => m is String)
      .cast<String>()
      .handleError((Object _) {}); // đứt mạng: coi như kênh đóng

  @override
  int? get closeCode => _socket.closeCode;

  @override
  Future<void> close() => _socket.close();
}
