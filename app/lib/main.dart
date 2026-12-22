// Điểm vào app CàPhê Go: theme sáng / tối theo máy.
// Chưa đăng nhập → màn Đăng nhập; đã đăng nhập → khung 4 tab (Trang chủ, Lịch sử, Điểm, Hồ sơ),
// nhân viên / chủ quán có thêm tab thứ 5 "Đơn của quán".
import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'auth_controller.dart';
import 'cart.dart';
import 'config.dart';
import 'live_socket.dart';
import 'push_firebase.dart';
import 'push_tokens.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/order_tracking_screen.dart';
import 'screens/points_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/shop_orders_screen.dart';
import 'session.dart';
import 'shop_orders.dart';
import 'theme.dart';

void main() {
  // Địa chỉ API đặt lúc build (--dart-define-from-file=env/….json, xem config.dart).
  // Thiếu hoặc sai thì hiện câu báo rõ, không mở app rồi lỗi mạng khó hiểu.
  final problem = apiBaseUrlProblem(apiBaseUrl);
  runApp(
    problem == null ? const CaPheGoApp() : ConfigErrorApp(message: problem),
  );
}

/// Màn báo bản build thiếu cấu hình (vd build bằng env/prod.json còn để trống).
class ConfigErrorApp extends StatelessWidget {
  const ConfigErrorApp({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CàPhê Go',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                message,
                key: const Key('config_error'),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CaPheGoApp extends StatefulWidget {
  const CaPheGoApp({
    super.key,
    this.httpClient,
    this.sessionStore,
    this.api,
    this.themeMode = ThemeMode.system,
    this.pushTokenSource,
    this.pushHintStore,
  });

  /// Để test thay bằng máy chủ giả; bỏ trống thì gọi mạng thật.
  final http.Client? httpClient;

  /// Để test thay bằng chỗ cất trong bộ nhớ; bỏ trống thì cất trong két sắt của máy.
  final SessionStore? sessionStore;

  /// Để test đưa sẵn bộ gọi server (thay cho [httpClient] + [sessionStore]).
  final ApiClient? api;

  /// Mặc định theo cài đặt sáng / tối của máy.
  final ThemeMode themeMode;

  /// Để test đưa bộ lấy mã điện thoại giả. Bỏ trống: gọi mạng thật thì dùng Firebase (Android),
  /// test đưa máy chủ giả thì không có thông báo đẩy.
  final PushTokenSource? pushTokenSource;

  /// Để test thay chỗ nhớ "đã nhắc tắt thông báo"; bỏ trống thì nhớ trong két sắt của máy.
  final PushHintStore? pushHintStore;

  @override
  State<CaPheGoApp> createState() => _CaPheGoAppState();
}

class _CaPheGoAppState extends State<CaPheGoApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final http.Client _http = widget.httpClient ?? http.Client();
  late final ApiClient _api =
      widget.api ??
      ApiClient(
        httpClient: _http,
        store: widget.sessionStore ?? SecureSessionStore(),
        // Kênh báo tin trực tiếp chỉ khi gọi mạng thật (test đưa máy chủ giả thì không mở kênh).
        liveConnector: widget.httpClient == null ? platformLiveConnector : null,
      );
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();

  // Thông báo đẩy: Firebase khi gọi mạng thật (Android); test đưa bộ giả hoặc không có.
  late final PushTokenSource? _pushSource =
      widget.pushTokenSource ??
      (widget.httpClient == null && widget.api == null
          ? platformPushTokenSource()
          : null);
  late final PushHintStore _pushHints =
      widget.pushHintStore ?? SecurePushHintStore();
  late final AuthController _auth = AuthController(
    _api,
    pushSource: _pushSource,
  );
  StreamSubscription<String>? _openedSub;

  /// Mã đơn của thông báo khách bấm lúc app chưa đăng nhập xong; mở khi vào được.
  String? _pendingOrder;

  @override
  void initState() {
    super.initState();
    _auth.addListener(_onAuthChanged);
    _auth.push?.onPermissionDenied = _remindNotificationsOff;
    final source = _pushSource;
    if (source != null) {
      _openedSub = source.openedOrders.listen(_openOrder, onError: (_) {});
      // App đóng hẳn, khách bấm thông báo để mở app.
      source.initialOpenedOrder().then((code) {
        if (code != null) _openOrder(code);
      }, onError: (_) {});
    }
    _auth.restore();
  }

  @override
  void dispose() {
    _openedSub?.cancel();
    _auth
      ..removeListener(_onAuthChanged)
      ..dispose();
    if (widget.httpClient == null) _http.close();
    super.dispose();
  }

  // Đăng xuất hoặc phiên hết khi đang ở màn phụ: đóng hết màn phụ để về thẳng màn Đăng nhập.
  void _onAuthChanged() {
    if (_auth.status == AuthStatus.signedOut) {
      _pendingOrder = null;
      _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    }
    final pending = _pendingOrder;
    if (_auth.status == AuthStatus.signedIn && pending != null) {
      _pendingOrder = null;
      _openOrder(pending);
    }
  }

  // Bấm thông báo "đơn sẵn sàng" → mở màn Theo dõi đơn của đúng đơn đó.
  void _openOrder(String orderCode) {
    if (_auth.status == AuthStatus.restoring) {
      _pendingOrder = orderCode; // đang đọc phiên đã cất: mở sau khi vào được
      return;
    }
    // Chưa đăng nhập: bỏ qua (người đăng nhập sau có thể không phải chủ đơn).
    if (_auth.status != AuthStatus.signedIn) return;
    // Thông báo này chỉ gửi cho khách.
    if (_auth.user?.role != 'customer') return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _navigatorKey.currentState?.push(
        MaterialPageRoute<void>(
          builder: (_) => OrderTrackingScreen(api: _api, orderCode: orderCode),
        ),
      );
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  // Khách từ chối quyền hiện thông báo: app vẫn chạy, chỉ nhắc nhẹ một lần (nhớ cả khi mở lại app).
  Future<void> _remindNotificationsOff() async {
    if (await _pushHints.wasShown()) return;
    await _pushHints.markShown();
    _messengerKey.currentState?.showSnackBar(
      const SnackBar(
        key: Key('push_denied_hint'),
        content: Text(
          'Bạn đã tắt thông báo nên app sẽ không báo khi đơn sẵn sàng. '
          'Có thể bật lại trong Cài đặt của máy.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CàPhê Go',
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: widget.themeMode,
      home: ListenableBuilder(
        listenable: _auth,
        builder: (context, _) => switch (_auth.status) {
          AuthStatus.restoring => const Scaffold(
            key: Key('splash'),
            body: Center(child: CircularProgressIndicator()),
          ),
          AuthStatus.signedOut => LoginScreen(auth: _auth),
          AuthStatus.signedIn => MainShell(auth: _auth),
        },
      ),
    );
  }
}

/// Khung 4 tab: Trang chủ, Lịch sử, Điểm, Hồ sơ. Đổi tab vẫn giữ nguyên trạng thái từng tab.
/// Nhân viên, chủ quán có thêm tab "Đơn của quán" (khách không thấy; server vẫn tự kiểm quyền).
class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.auth});

  final AuthController auth;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  /// Giỏ hàng của phiên đang mở; đăng xuất thì khung này bị bỏ và giỏ mất theo.
  final CartController _cart = CartController();

  @override
  void dispose() {
    _cart.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showShop = canSeeShopOrders(widget.auth.user?.role);
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          HomeScreen(api: widget.auth.api, cart: _cart),
          HistoryScreen(
            api: widget.auth.api,
            cart: _cart,
            active: _index == 1,
            onBrowseMenu: () => setState(() => _index = 0),
          ),
          const PointsScreen(),
          ProfileScreen(auth: widget.auth),
          if (showShop)
            ShopOrdersScreen(api: widget.auth.api, active: _index == 4),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          const NavigationDestination(
            key: Key('tab_home'),
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: HomeScreen.title,
          ),
          const NavigationDestination(
            key: Key('tab_history'),
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: HistoryScreen.title,
          ),
          const NavigationDestination(
            key: Key('tab_points'),
            icon: Icon(Icons.stars_outlined),
            selectedIcon: Icon(Icons.stars),
            label: PointsScreen.title,
          ),
          const NavigationDestination(
            key: Key('tab_profile'),
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: ProfileScreen.title,
          ),
          if (showShop)
            const NavigationDestination(
              key: Key('tab_shop_orders'),
              icon: Icon(Icons.storefront_outlined),
              selectedIcon: Icon(Icons.storefront),
              label: 'Đơn quán',
            ),
        ],
      ),
    );
  }
}
