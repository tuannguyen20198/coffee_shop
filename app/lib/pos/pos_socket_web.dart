// Bản web: WebSocket của trình duyệt.
import 'dart:js_interop';

@JS('WebSocket')
extension type _WebSocket._(JSObject _) implements JSObject {
  external factory _WebSocket(String url);
  external void send(String data);
  external void close();
  external set onopen(JSFunction? f);
  external set onmessage(JSFunction? f);
  external set onclose(JSFunction? f);
}

void Function() connect(
  Uri url,
  String token, {
  required void Function() onMessage,
  required void Function() onClose,
}) {
  final socket = _WebSocket(url.toString());
  socket
    ..onopen = ((JSAny? _) => socket.send(token)).toJS
    ..onmessage = ((JSAny? _) => onMessage()).toJS
    ..onclose = ((JSAny? _) => onClose()).toJS;
  return () {
    socket
      ..onclose = null
      ..close();
  };
}
