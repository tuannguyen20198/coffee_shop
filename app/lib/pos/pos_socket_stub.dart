/// Nền tảng không có WebSocket: không có kênh, các màn chỉ hỏi định kỳ.
void Function() connect(
  Uri url,
  String token, {
  required void Function() onMessage,
  required void Function() onClose,
}) => () {};
