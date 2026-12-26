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

/// "#RRGGBB" → màu; sai dạng thì null.
Color? parseHexColor(Object? value) {
  if (value is! String || !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(value)) {
    return null;
  }
  return Color(0xFF000000 | int.parse(value.substring(1), radix: 16));
}

/// Giao diện quán cơm (quầy và trang khách): nâu, kem, trắng; chữ và nút lớn.
/// [brand] là màu riêng của quán.
ThemeData buildPosTheme([Color? brand]) {
  final brown = brand ?? const Color(0xFF6D3B1F);
  const cream = Color(0xFFFBF6EC);
  const white = Color(0xFFFFFFFF);
  // Quán chọn màu sáng thì chữ trên đó phải là màu đậm mới đọc được.
  final onBrand = ThemeData.estimateBrightnessForColor(brown) == Brightness.dark
      ? white
      : const Color(0xFF2B1B10);
  const line = Color(0xFFEADFCB);
  final base = buildAppTheme();
  final scheme = ColorScheme.fromSeed(
    seedColor: brown,
    primary: brown,
    onPrimary: onBrand,
    primaryContainer: const Color(0xFFF6E3C5),
    onPrimaryContainer: brown,
    secondaryContainer: const Color(0xFFFFE3A0),
    surface: cream,
  );
  RoundedRectangleBorder round(double r) =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));
  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: cream,
    appBarTheme: AppBarTheme(
      backgroundColor: brown,
      foregroundColor: onBrand,
      centerTitle: false,
      elevation: 0,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(
        color: onBrand,
        fontWeight: FontWeight.w800,
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: onBrand,
      unselectedLabelColor: onBrand.withValues(alpha: 0.8),
      indicatorColor: const Color(0xFFFFE3A0),
    ),
    cardTheme: CardThemeData(
      color: white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: line),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: white,
      selectedColor: const Color(0xFFFFE3A0),
      showCheckmark: false,
      side: const BorderSide(color: line),
      shape: const StadiumBorder(),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: line),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 56),
        textStyle: base.textTheme.titleMedium,
        shape: round(16),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: round(16),
      ),
    ),
    dialogTheme: DialogThemeData(backgroundColor: white, shape: round(20)),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
