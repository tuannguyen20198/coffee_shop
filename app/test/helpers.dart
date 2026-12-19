// Dùng chung cho test: máy chủ giả, màn 360 px như điện thoại nhỏ.
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:caphe_go/theme.dart';

/// Máy chủ giả luôn trả {"data":{"status":"ok"}}: test không gọi mạng thật.
http.Client okServer() =>
    MockClient((_) async => http.Response('{"data":{"status":"ok"}}', 200));

/// Màn rộng 360 px (điện thoại nhỏ).
void usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(360 * 3, 740 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Bọc một widget trong MaterialApp có theme của app (sáng hoặc tối).
Widget themed(Widget child, {Brightness brightness = Brightness.light}) =>
    MaterialApp(
      theme: buildAppTheme(brightness),
      home: Scaffold(body: child),
    );
