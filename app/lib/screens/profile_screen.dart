// Màn 11 — Hồ sơ. Nội dung theo docs/dac-ta/man-hinh.md, mục 11 (UC02).
// Tạm thời: tên màn + danh sách các màn phụ để bấm thử, CHỈ ở bản chạy thử (debug/profile),
// bản phát hành không có. Bài sau mỗi màn sẽ mở từ đúng chỗ của nó và bỏ danh sách này.
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'cart_screen.dart';
import 'checkout_screen.dart';
import 'login_screen.dart';
import 'notifications_screen.dart';
import 'order_tracking_screen.dart';
import 'product_detail_screen.dart';
import 'shop_admin_screen.dart';
import 'welcome_screen.dart';

/// Có hiện danh sách màn chạy thử không: có ở bản debug / profile, không có ở bản phát hành.
const bool showDevScreenList = !kReleaseMode;

/// Các màn phụ (không phải tab) theo thứ tự trong man-hinh.md.
final List<({String key, String title, WidgetBuilder builder})> devScreens = [
  (
    key: 'welcome',
    title: WelcomeScreen.title,
    builder: (_) => const WelcomeScreen(),
  ),
  (key: 'login', title: LoginScreen.title, builder: (_) => const LoginScreen()),
  (
    key: 'product_detail',
    title: ProductDetailScreen.title,
    builder: (_) => const ProductDetailScreen(),
  ),
  (key: 'cart', title: CartScreen.title, builder: (_) => const CartScreen()),
  (
    key: 'checkout',
    title: CheckoutScreen.title,
    builder: (_) => const CheckoutScreen(),
  ),
  (
    key: 'order_tracking',
    title: OrderTrackingScreen.title,
    builder: (_) => const OrderTrackingScreen(),
  ),
  (
    key: 'notifications',
    title: NotificationsScreen.title,
    builder: (_) => const NotificationsScreen(),
  ),
  (
    key: 'shop_admin',
    title: ShopAdminScreen.title,
    builder: (_) => const ShopAdminScreen(),
  ),
];

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.showDevList = showDevScreenList});

  static const String title = 'Hồ sơ';

  /// Để test bật / tắt danh sách màn chạy thử.
  final bool showDevList;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(title)),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                title,
                key: const Key('screen_title'),
                style: theme.textTheme.headlineSmall,
              ),
            ),
          ),
          if (showDevList) ...[
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                'Màn chạy thử (chỉ có ở bản chạy thử)',
                key: const Key('dev_screen_list'),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
            for (final s in devScreens)
              ListTile(
                key: Key('dev_open_${s.key}'),
                title: Text(s.title),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: s.builder)),
              ),
          ],
        ],
      ),
    );
  }
}
