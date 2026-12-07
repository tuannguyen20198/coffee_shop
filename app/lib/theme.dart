// Giao diện chung của app CàPhê Go.
import 'package:material_ui/material_ui.dart';

/// Màu chủ của thương hiệu CàPhê Go.
const Color brandColor = Color(0xFFC2410C);

/// Theme Material 3: bảng màu sinh từ [brandColor], màu chủ (primary) giữ
/// đúng #C2410C thay vì để Material tự pha ra sắc độ khác.
ThemeData buildAppTheme() {
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: brandColor,
      primary: brandColor,
    ),
  );
}
