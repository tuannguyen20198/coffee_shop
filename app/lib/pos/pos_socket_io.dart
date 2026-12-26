// Bản iOS / Android / máy tính: WebSocket có sẵn của dart:io.
import 'dart:async';
import 'dart:io';

void Function() connect(
  Uri url,
  String token, {
  required void Function() onMessage,
  required void Function() onClose,
}) {
  WebSocket? socket;
  var closed = false;
  unawaited(
    WebSocket.connect(url.toString()).then((s) {
      if (closed) return s.close();
      socket = s
        ..pingInterval = const Duration(seconds: 30)
        ..add(token)
        ..listen((_) => onMessage(), onDone: onClose, onError: (Object _) {});
      return Future<void>.value();
    }, onError: (Object _) => onClose()),
  );
  return () {
    closed = true;
    socket?.close();
  };
}
