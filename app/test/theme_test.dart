import 'package:caphe_go/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('màu chủ #C2410C ở cả chế độ sáng và tối', () {
    expect(brandColor, const Color(0xFFC2410C));
    for (final b in Brightness.values) {
      final theme = buildAppTheme(b);
      expect(theme.brightness, b);
      expect(theme.colorScheme.primary, brandColor, reason: '$b');
      expect(theme.extension<AppColors>(), isNotNull, reason: '$b');
    }
  });

  test('chế độ tối có nền tối, chữ sáng', () {
    final dark = buildAppTheme(Brightness.dark).colorScheme;
    final light = buildAppTheme(Brightness.light).colorScheme;
    expect(dark.surface.computeLuminance(), lessThan(0.2));
    expect(dark.onSurface.computeLuminance(), greaterThan(0.6));
    expect(light.surface.computeLuminance(), greaterThan(0.8));
  });

  test('cỡ chữ lấy từ AppFontSizes', () {
    final t = buildAppTheme().textTheme;
    expect(t.bodyMedium?.fontSize, AppFontSizes.body);
    expect(t.titleMedium?.fontSize, AppFontSizes.subtitle);
    expect(t.headlineSmall?.fontSize, AppFontSizes.headline);
  });
}
