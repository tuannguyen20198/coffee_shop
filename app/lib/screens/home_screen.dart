// Màn 3 — Trang chủ. Nội dung theo docs/dac-ta/man-hinh.md, mục 3 (UC03).
// Tạm thời chỉ hiện tên màn và dòng trạng thái máy chủ (GET /health); bài sau làm lưới món.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../health.dart';
import '../widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.api});

  static const String title = 'Trang chủ';

  /// Mọi lần gọi server đi qua đây (kèm vé, tự đổi vé).
  final ApiClient api;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  ServerStatus _status = ServerStatus.checking;
  String _reply = '';

  @override
  void initState() {
    super.initState();
    unawaited(_checkServer());
  }

  Future<void> _checkServer() async {
    if (_status != ServerStatus.checking) {
      setState(() => _status = ServerStatus.checking);
    }
    try {
      final reply = await fetchHealthStatus(widget.api);
      if (!mounted) return;
      setState(() {
        _status = ServerStatus.ok;
        _reply = reply;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _status = ServerStatus.failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ScreenPlaceholder(
      title: HomeScreen.title,
      bottom: ServerStatusBar(
        status: _status,
        reply: _reply,
        onRetry: _checkServer,
      ),
    );
  }
}
