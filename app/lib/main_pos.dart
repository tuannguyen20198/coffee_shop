// Ứng dụng quầy bán hàng quán cơm tấm TÁM TÁM BỒNG (nhân viên, chủ quán).
// Chạy: flutter run -t lib/main_pos.dart. Bản web (PWA): scripts/build-web.sh.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'auth_controller.dart';
import 'config.dart';
import 'pos/pos_screen.dart';
import 'screens/login_screen.dart';
import 'session.dart';
import 'theme.dart';

void main() => runApp(const TamBongApp());

class TamBongApp extends StatefulWidget {
  const TamBongApp({super.key, this.api});
  final ApiClient? api;

  @override
  State<TamBongApp> createState() => _TamBongAppState();
}

class _TamBongAppState extends State<TamBongApp> {
  late final _auth = AuthController(
    widget.api ??
        ApiClient(
          httpClient: http.Client(),
          store: SecureSessionStore(),
          // Bản web do chính server phục vụ: không khai API_BASE_URL thì gọi cùng địa chỉ.
          baseUrl: kIsWeb && !const bool.hasEnvironment('API_BASE_URL')
              ? '${Uri.base.origin}/api/v1'
              : apiBaseUrl,
        ),
  );
  final _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    // Đăng xuất / hết phiên: đóng hết hộp thoại đang mở.
    _auth.addListener(() {
      _navigator.currentState?.popUntil((route) => route.isFirst);
    });
    _auth.restore();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'TÁM TÁM BỒNG',
    navigatorKey: _navigator,
    theme: buildPosTheme(),
    home: ListenableBuilder(
      listenable: _auth,
      builder: (context, _) => switch (_auth.status) {
        AuthStatus.restoring => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
        AuthStatus.signedOut => LoginScreen(auth: _auth),
        AuthStatus.signedIn when _auth.user?.role != 'customer' => PosScreen(
          auth: _auth,
        ),
        AuthStatus.signedIn => Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Tài khoản này không phải nhân viên của quán.'),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _auth.logout,
                  child: const Text('Đăng xuất'),
                ),
              ],
            ),
          ),
        ),
      },
    ),
  );
}
