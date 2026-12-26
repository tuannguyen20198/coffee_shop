// Tải một địa chỉ GET rồi dựng nội dung; lỗi thì hiện câu của server và nút thử lại.
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';

class LoadView extends StatefulWidget {
  const LoadView({
    super.key,
    required this.api,
    required this.path,
    required this.builder,
  });
  final ApiClient api;
  final String path;

  /// [reload] để gọi sau khi vừa ghi gì đó.
  final Widget Function(dynamic data, Future<void> Function() reload) builder;

  @override
  State<LoadView> createState() => _LoadViewState();
}

class _LoadViewState extends State<LoadView> {
  Object? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await widget.api.get(widget.path);
      if (mounted) {
        setState(() {
          _data = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: TextButton(onPressed: _load, child: Text('$_error Thử lại')),
      );
    }
    if (_data == null) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return widget.builder(_data, _load);
  }
}
