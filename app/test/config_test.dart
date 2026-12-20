import 'dart:io';

import 'package:caphe_go/config.dart';
import 'package:caphe_go/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('apiBaseUrlProblem', () {
    test('địa chỉ http / https hợp lệ: không lỗi', () {
      expect(apiBaseUrlProblem('http://10.0.2.2:3000/api/v1'), isNull);
      expect(apiBaseUrlProblem('https://api.caphego.vn/api/v1'), isNull);
    });

    test('để trống (env/prod.json chưa điền): báo chỉ chỗ điền', () {
      expect(apiBaseUrlProblem(''), contains('app/env/prod.json'));
      expect(apiBaseUrlProblem('   '), contains('API_BASE_URL'));
    });

    test('sai dạng: báo phải có http:// hoặc https://', () {
      for (final bad in ['10.0.2.2:3000/api/v1', 'ftp://x/api', 'http://']) {
        expect(apiBaseUrlProblem(bad), contains('http://'), reason: bad);
      }
    });

    test(
      'flutter test không truyền file env: dùng địa chỉ chạy thử, hợp lệ',
      () {
        expect(apiBaseUrl, 'http://localhost:3000/api/v1');
        expect(apiBaseUrlProblem(apiBaseUrl), isNull);
      },
    );
  });

  testWidgets('ConfigErrorApp hiện câu báo thiếu cấu hình', (tester) async {
    await tester.pumpWidget(ConfigErrorApp(message: apiBaseUrlProblem('')!));
    expect(find.byKey(const Key('config_error')), findsOneWidget);
    expect(find.textContaining('API_BASE_URL'), findsOneWidget);
  });

  test('app/env/*.json không chứa gì ngoài API_BASE_URL (không để bí mật)', () {
    // Đọc bằng dart:io trong test: chỉ kiểm tên khóa, không phải nơi để bí mật.
    for (final name in ['dev', 'prod']) {
      final text = _read('env/$name.json');
      final keys = RegExp(r'"([^"]+)"\s*:').allMatches(text).map((m) => m[1]);
      expect(keys.toList(), ['API_BASE_URL'], reason: 'env/$name.json');
    }
  });
}

String _read(String path) => File(path).readAsStringSync();
