// Màn giới thiệu quán "CàPhê Go" — toàn bộ nằm trong một file.
// Không dùng gói ngoài, không tải ảnh từ mạng: ảnh món là khối màu bo góc.
import 'package:material_ui/material_ui.dart';

void main() => runApp(const CaPheGoApp());

/// Màu chủ đạo của banner.
const Color bannerColor = Color(0xFFC2410C);

/// Một món trong thực đơn. Giá lưu kiểu int (đơn vị đồng).
class MenuItem {
  const MenuItem({
    required this.id,
    required this.name,
    required this.price,
    required this.color,
  });

  final String id;
  final String name;
  final int price;
  final Color color;
}

/// Danh sách món — một List hằng.
const List<MenuItem> menuItems = [
  MenuItem(
    id: 'ca_phe_sua',
    name: 'Cà phê sữa',
    price: 29000,
    color: Color(0xFF8D6E63),
  ),
  MenuItem(
    id: 'bac_xiu',
    name: 'Bạc xỉu',
    price: 32000,
    color: Color(0xFFD7B899),
  ),
  MenuItem(
    id: 'tra_dao',
    name: 'Trà đào',
    price: 35000,
    color: Color(0xFFFFAB76),
  ),
  MenuItem(
    id: 'banh_mi',
    name: 'Bánh mì',
    price: 27000,
    color: Color(0xFFE0A84E),
  ),
];

/// Định dạng giá: 29000 -> "29.000đ".
String formatPrice(int value) {
  final digits = value.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  buffer.write('đ');
  return buffer.toString();
}

class CaPheGoApp extends StatelessWidget {
  const CaPheGoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CàPhê Go',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: bannerColor),
      ),
      home: const IntroScreen(),
    );
  }
}

class IntroScreen extends StatelessWidget {
  const IntroScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'CàPhê Go',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              'Đặt trước, lấy liền',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall,
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const InfoBanner(),
          const SizedBox(height: 20),
          Text(
            'Thực đơn',
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          const MenuGrid(items: menuItems),
        ],
      ),
    );
  }
}

/// Banner cam: giờ mở cửa và địa chỉ.
class InfoBanner extends StatelessWidget {
  const InfoBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Colors.white);

    return Container(
      key: const Key('info_banner'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bannerColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _line(Icons.schedule, 'Mở cửa 7:00 – 22:00 mỗi ngày', style),
          const SizedBox(height: 8),
          _line(
            Icons.place_outlined,
            '123 Nguyễn Huệ, Quận 1, TP. Hồ Chí Minh',
            style,
          ),
        ],
      ),
    );
  }

  // Icon + chữ; chữ dài thì tự xuống dòng thay vì tràn.
  Widget _line(IconData icon, String text, TextStyle? style) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: Colors.white, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: style)),
      ],
    );
  }
}

/// Lưới hai cột. Ghép từng cặp món thành một hàng để chiều cao thẻ
/// co giãn theo nội dung (không tràn khi chữ to hoặc màn hẹp 360 px).
class MenuGrid extends StatelessWidget {
  const MenuGrid({super.key, required this.items});

  final List<MenuItem> items;

  static const double spacing = 12;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: spacing));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: MenuCard(item: items[i])),
              const SizedBox(width: spacing),
              Expanded(
                child: i + 1 < items.length
                    ? MenuCard(item: items[i + 1])
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

/// Thẻ món: khối màu bo góc làm ảnh, tên và giá.
class MenuCard extends StatelessWidget {
  const MenuCard({super.key, required this.item});

  final MenuItem item;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Card(
      key: Key('item_${item.id}'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: item.color,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              item.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              formatPrice(item.price),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium?.copyWith(
                color: bannerColor,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
