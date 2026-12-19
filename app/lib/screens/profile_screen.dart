// Màn 11 — Hồ sơ. Nội dung theo docs/dac-ta/man-hinh.md, mục 11 (UC02).
// Có: email đang đăng nhập, nút "Đăng xuất". Chưa có: "Xóa tài khoản" (bài sau).
// Tạm thời: danh sách các màn phụ để bấm thử, CHỈ ở bản chạy thử (debug/profile),
// bản phát hành không có. Bài sau mỗi màn sẽ mở từ đúng chỗ của nó và bỏ danh sách này.
// Đăng nhập (khi chưa đăng nhập) đã mở từ đúng chỗ nên không còn trong danh sách.
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../auth_controller.dart';

import 'cart_screen.dart';
import 'checkout_screen.dart';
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

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.auth,
    this.showDevList = showDevScreenList,
  });

  static const String title = 'Hồ sơ';

  final AuthController auth;

  /// Để test bật / tắt danh sách màn chạy thử.
  final bool showDevList;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _loggingOut = false;

  // Đăng xuất xong, app tự về màn Đăng nhập (main.dart nghe AuthController).
  Future<void> _logout() async {
    setState(() => _loggingOut = true);
    try {
      await widget.auth.logout();
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final email = widget.auth.user?.email ?? '';
    return Scaffold(
      appBar: AppBar(title: const Text(ProfileScreen.title)),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                ProfileScreen.title,
                key: const Key('screen_title'),
                style: theme.textTheme.headlineSmall,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.mail_outline),
            title: const Text('Email đang đăng nhập'),
            subtitle: Text(email, key: const Key('profile_email')),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: OutlinedButton.icon(
              key: const Key('logout_button'),
              onPressed: _loggingOut ? null : _logout,
              icon: _loggingOut
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.logout),
              label: const Text('Đăng xuất'),
            ),
          ),
          if (widget.showDevList) ...[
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
