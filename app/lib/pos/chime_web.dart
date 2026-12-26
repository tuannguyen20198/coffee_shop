// Tiếng "ting ting" tự tạo trong bộ nhớ, phát bằng thẻ audio của trình duyệt.
import 'dart:convert';
import 'dart:js_interop';
import 'dart:math';
import 'dart:typed_data';

@JS('Audio')
extension type _Audio._(JSObject _) implements JSObject {
  external factory _Audio(String src);
  external JSPromise<JSAny?> play();
  external void pause();
  external set muted(bool value);
  external set currentTime(num value);
}

/// Một thẻ duy nhất: Safari chỉ mở tiếng cho đúng thẻ đã được chạm.
final _audio = _Audio('data:audio/wav;base64,${base64Encode(_wav())}');
bool _unlocked = false;

Uint8List _wav() {
  const rate = 8000;
  final samples = <int>[
    for (final freq in const [880, 1175])
      for (var i = 0; i < rate ~/ 5; i++)
        128 +
            (100 * (1 - i / (rate / 5)) * sin(2 * pi * freq * i / rate))
                .round(),
  ];
  final header = ByteData(44);
  void text(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      header.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  header.setUint32(4, 36 + samples.length, Endian.little);
  text(8, 'WAVEfmt ');
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little); // PCM
  header.setUint16(22, 1, Endian.little); // một kênh
  header.setUint32(24, rate, Endian.little);
  header.setUint32(28, rate, Endian.little);
  header.setUint16(32, 1, Endian.little);
  header.setUint16(34, 8, Endian.little); // 8 bit
  text(36, 'data');
  header.setUint32(40, samples.length, Endian.little);
  return Uint8List.fromList([...header.buffer.asUint8List(), ...samples]);
}

void play() {
  _audio
    ..muted = false
    ..currentTime = 0;
  // Trình duyệt chặn (chưa chạm vào trang) thì bỏ qua, còn thông báo trên màn.
  _audio.play().toDart.catchError((_) => null);
}

Future<void> unlock() async {
  if (_unlocked) return;
  _unlocked = true;
  _audio.muted = true;
  try {
    await _audio.play().toDart;
    _audio
      ..pause()
      ..muted = false;
  } catch (_) {
    _unlocked = false; // trình duyệt chưa cho: thử lại ở lần chạm sau
  }
}
