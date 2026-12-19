// Màn 11 — Hồ sơ. Nội dung theo docs/dac-ta/man-hinh.md, mục 11 (UC02).
// Có: email đang đăng nhập, nút "Đăng xuất", nút "Xóa tài khoản" (UC02, việc 6 DELETE /me — chỉ khách).
// Xóa tài khoản: hỏi lại, nói rõ không hoàn tác được; khóa nút khi chờ; xong thì về màn Đăng nhập;
// lỗi / mất mạng thì báo dưới nút, vẫn đăng nhập, bấm lại được.
// Tạm thời: danh sách các màn phụ để bấm thử, CHỈ ở bản chạy thử (debug/profile),
// bản phát hành không có. Bài sau mỗi màn sẽ mở từ đúng chỗ của nó và bỏ danh sách này.
// Đăng nhập (khi chưa đăng nhập), Chi tiết món (bấm món ở Trang chủ), Giỏ hàng (nút giỏ ở Trang chủ),
// Thanh toán (nút Thanh toán ở Giỏ hàng) và Theo dõi đơn (nút Xem đơn sau khi đặt) đã mở từ đúng chỗ
// nên không còn trong danh sách.
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../auth_controller.dart';

import 'notifications_screen.dart';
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
  bool _deleting = false;
  String? _deleteError;

  bool get _busy => _loggingOut || _deleting;

  // Đăng xuất xong, app tự về màn Đăng nhập (main.dart nghe AuthController).
  Future<void> _logout() async {
    setState(() => _loggingOut = true);
    try {
      await widget.auth.logout();
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  Future<void> _confirmDelete() async {
    final email = widget.auth.user?.email ?? '';
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) {
        final error = Theme.of(context).colorScheme.error;
        return AlertDialog(
          title: const Text('Xóa tài khoản?'),
          content: Text(
            'Tài khoản $email sẽ bị xóa và không lấy lại được. '
            'Mọi máy đang đăng nhập sẽ bị đăng xuất. '
            'Lần sau đăng nhập bằng email này sẽ là tài khoản mới, '
            'không còn lịch sử đơn và điểm cũ.',
          ),
          actions: [
            TextButton(
              key: const Key('delete_dialog_no'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Không'),
            ),
            TextButton(
              key: const Key('delete_dialog_yes'),
              style: TextButton.styleFrom(foregroundColor: error),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Xóa tài khoản'),
            ),
          ],
        );
      },
    );
    if (yes != true || !mounted || _busy) return;

    // Lấy trước: xóa xong màn này bị bỏ, thông báo hiện trên màn Đăng nhập.
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _deleting = true;
      _deleteError = null;
    });
    try {
      await widget.auth.deleteAccount();
      messenger.showSnackBar(const SnackBar(content: Text('Đã xóa tài khoản')));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(
        () => _deleteError = e.isNetwork
            ? 'Mất mạng, tài khoản vẫn còn. Bấm lại để thử.'
            : e.message,
      );
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final email = widget.auth.user?.email ?? '';
    final isCustomer = widget.auth.user?.role == 'customer';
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
              onPressed: _busy ? null : _logout,
              icon: _loggingOut
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.logout),
              label: const Text('Đăng xuất'),
            ),
          ),
          if (isCustomer) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextButton.icon(
                key: const Key('delete_account_button'),
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
                onPressed: _busy ? null : _confirmDelete,
                icon: _deleting
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.delete_forever_outlined),
                label: const Text('Xóa tài khoản'),
              ),
            ),
            if (_deleteError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  _deleteError!,
                  key: const Key('delete_account_error'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
          ],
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
