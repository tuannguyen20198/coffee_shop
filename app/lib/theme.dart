// Giao diện chung của app CàPhê Go: màu và cỡ chữ CHỈ khai ở file này.
// Màn hình và widget lấy màu qua `Theme.of(context).colorScheme` / `AppColors.of(context)`,
// lấy cỡ chữ qua `Theme.of(context).textTheme`; không ghi mã màu hay fontSize ở chỗ khác.
import 'package:material_ui/material_ui.dart';

/// Màu chủ của thương hiệu CàPhê Go.
const Color brandColor = Color(0xFFC2410C);

/// Cỡ chữ của cả app (đơn vị logical pixel, người dùng phóng chữ thì nhân lên theo).
abstract final class AppFontSizes {
  static const double display = 32; // tên quán ở màn chào
  static const double headline = 24; // tiêu đề lớn trong màn
  static const double title = 20; // tiêu đề thanh trên cùng
  static const double subtitle = 16; // tên món, tiêu đề thẻ
  static const double body = 15; // chữ thường
  static const double bodySmall = 13; // chú thích, dòng phụ
  static const double label = 15; // chữ trên nút
  static const double labelSmall = 12; // chữ dưới biểu tượng tab
}

/// Màu riêng của app mà `ColorScheme` không có sẵn (ví dụ màu "thành công").
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({required this.success, required this.imagePlaceholder});

  /// Chữ báo việc đã xong, máy chủ kết nối được.
  final Color success;

  /// Nền ô ảnh món khi món chưa có ảnh hoặc ảnh chưa tải được.
  final Color imagePlaceholder;

  static const light = AppColors(
    success: Color(0xFF2E7D32),
    imagePlaceholder: Color(0xFFF3E3D3),
  );
  static const dark = AppColors(
    success: Color(0xFF81C784),
    imagePlaceholder: Color(0xFF3A2A20),
  );

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>()!;

  @override
  AppColors copyWith({Color? success, Color? imagePlaceholder}) => AppColors(
    success: success ?? this.success,
    imagePlaceholder: imagePlaceholder ?? this.imagePlaceholder,
  );

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    return AppColors(
      success: Color.lerp(success, other.success, t)!,
      imagePlaceholder: Color.lerp(
        imagePlaceholder,
        other.imagePlaceholder,
        t,
      )!,
    );
  }
}

const TextTheme _textSizes = TextTheme(
  displaySmall: TextStyle(
    fontSize: AppFontSizes.display,
    fontWeight: FontWeight.w700,
  ),
  headlineSmall: TextStyle(
    fontSize: AppFontSizes.headline,
    fontWeight: FontWeight.w700,
  ),
  titleLarge: TextStyle(
    fontSize: AppFontSizes.title,
    fontWeight: FontWeight.w600,
  ),
  titleMedium: TextStyle(
    fontSize: AppFontSizes.subtitle,
    fontWeight: FontWeight.w600,
  ),
  bodyLarge: TextStyle(fontSize: AppFontSizes.subtitle),
  bodyMedium: TextStyle(fontSize: AppFontSizes.body),
  bodySmall: TextStyle(fontSize: AppFontSizes.bodySmall),
  labelLarge: TextStyle(
    fontSize: AppFontSizes.label,
    fontWeight: FontWeight.w600,
  ),
  labelSmall: TextStyle(fontSize: AppFontSizes.labelSmall),
);

/// Theme Material 3 cho chế độ sáng hoặc tối. Bảng màu sinh từ [brandColor];
/// màu chủ (primary) giữ đúng #C2410C ở cả hai chế độ thay vì để Material tự pha sắc khác.
ThemeData buildAppTheme([Brightness brightness = Brightness.light]) {
  final scheme = ColorScheme.fromSeed(
    seedColor: brandColor,
    brightness: brightness,
    primary: brandColor,
    onPrimary: const Color(0xFFFFFFFF),
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    textTheme: _textSizes,
    extensions: [
      brightness == Brightness.dark ? AppColors.dark : AppColors.light,
    ],
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        textStyle: _textSizes.labelLarge,
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
  );
}

/// Giao diện quầy bán hàng quán cơm tấm TÁM TÁM BỒNG: nâu, trắng, vàng nhẹ; chữ và nút lớn.
ThemeData buildPosTheme() {
  const brown = Color(0xFF6D3B1F);
  final base = buildAppTheme();
  final scheme = ColorScheme.fromSeed(
    seedColor: brown,
    primary: brown,
    onPrimary: const Color(0xFFFFFFFF),
    secondaryContainer: const Color(0xFFFFE8A3),
    surface: const Color(0xFFFFFCF5),
  );
  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 56),
        textStyle: base.textTheme.titleMedium,
      ),
    ),
  );
}
