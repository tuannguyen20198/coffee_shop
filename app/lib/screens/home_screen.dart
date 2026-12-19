// Màn 3 — Trang chủ. Nội dung theo docs/dac-ta/man-hinh.md, mục 3 (UC03).
// Tạm thời chỉ hiện tên màn và dòng trạng thái máy chủ (GET /health); bài sau làm lưới món.
import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../health.dart';
import '../widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.httpClient});

  static const String title = 'Trang chủ';

  /// Để test thay bằng máy chủ giả; bỏ trống thì gọi mạng thật.
  final http.Client? httpClient;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final http.Client _client = widget.httpClient ?? http.Client();
  ServerStatus _status = ServerStatus.checking;
  String _reply = '';

  @override
  void initState() {
    super.initState();
    unawaited(_checkServer());
  }

  @override
  void dispose() {
    if (widget.httpClient == null) _client.close();
    super.dispose();
  }

  Future<void> _checkServer() async {
    if (_status != ServerStatus.checking) {
      setState(() => _status = ServerStatus.checking);
    }
    try {
      final reply = await fetchHealthStatus(_client);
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
