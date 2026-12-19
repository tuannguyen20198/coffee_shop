// Màn 10 — Thông báo. Nội dung theo docs/dac-ta/man-hinh.md, mục 10 (chưa có use case).
// Tạm thời chỉ hiện tên màn; bài sau làm nội dung thật.
import 'package:material_ui/material_ui.dart';

import '../widgets.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  static const String title = 'Thông báo';

  @override
  Widget build(BuildContext context) => const ScreenPlaceholder(title: title);
}
