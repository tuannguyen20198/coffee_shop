// Điểm vào app CàPhê Go: theme sáng / tối theo máy, khung 4 tab dưới đáy.
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/points_screen.dart';
import 'screens/profile_screen.dart';
import 'theme.dart';

void main() => runApp(const CaPheGoApp());

class CaPheGoApp extends StatelessWidget {
  const CaPheGoApp({
    super.key,
    this.httpClient,
    this.themeMode = ThemeMode.system,
  });

  /// Để test thay bằng máy chủ giả; bỏ trống thì gọi mạng thật.
  final http.Client? httpClient;

  /// Mặc định theo cài đặt sáng / tối của máy.
  final ThemeMode themeMode;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CàPhê Go',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: themeMode,
      home: MainShell(httpClient: httpClient),
    );
  }
}

/// Khung 4 tab: Trang chủ, Lịch sử, Điểm, Hồ sơ. Đổi tab vẫn giữ nguyên trạng thái từng tab.
class MainShell extends StatefulWidget {
  const MainShell({super.key, this.httpClient});

  final http.Client? httpClient;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          HomeScreen(httpClient: widget.httpClient),
          const HistoryScreen(),
          const PointsScreen(),
          const ProfileScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            key: Key('tab_home'),
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: HomeScreen.title,
          ),
          NavigationDestination(
            key: Key('tab_history'),
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: HistoryScreen.title,
          ),
          NavigationDestination(
            key: Key('tab_points'),
            icon: Icon(Icons.stars_outlined),
            selectedIcon: Icon(Icons.stars),
            label: PointsScreen.title,
          ),
          NavigationDestination(
            key: Key('tab_profile'),
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: ProfileScreen.title,
          ),
        ],
      ),
    );
  }
}
