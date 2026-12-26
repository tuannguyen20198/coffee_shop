// Trang đặt món cho khách của một quán (không đăng nhập, nhận tại quán).
// Chạy: flutter run -t lib/main_shop.dart. Bản web: scripts/build-web.sh, mở ở /shop/<tên-quán>.
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'session.dart';
import 'shop/order_store.dart';
import 'shop/shop_screen.dart';
import 'shop/shop_slug.dart';
import 'theme.dart';
import 'web_api_url.dart';

void main() => runApp(
  ShopApp(
    slug: shopSlugFromUri(Uri.base),
    tableToken: tableTokenFromUri(Uri.base),
  ),
);

class ShopApp extends StatefulWidget {
  const ShopApp({super.key, this.api, this.store, this.slug, this.tableToken});
  final ApiClient? api;
  final OrderStore? store;
  final String? slug;
  final String? tableToken;

  @override
  State<ShopApp> createState() => _ShopAppState();
}

class _ShopAppState extends State<ShopApp> {
  late final _api =
      widget.api ??
      // Khách không có phiên đăng nhập: không gửi vé nào.
      ApiClient(
        httpClient: http.Client(),
        store: MemorySessionStore(),
        baseUrl: webAwareApiUrl(),
        shop: widget.slug,
      );
  late final _store = widget.store ?? DeviceOrderStore(shop: widget.slug);
  String _name = '';
  String? _logo;
  Color? _color;

  @override
  void initState() {
    super.initState();
    _loadInfo();
  }

  /// Tên, logo, màu của quán. Lỗi thì vẫn đặt món được với giao diện mặc định.
  Future<void> _loadInfo() async {
    try {
      final data = await _api.get('/shop/info');
      if (!mounted || data is! Map) return;
      setState(() {
        if (data['name'] case final String name) _name = name;
        if (data['logo_url'] case final String logo) _logo = logo;
        _color = parseHexColor(data['color']);
      });
    } on ApiException {
      // Giữ giao diện mặc định; danh sách món có nút Thử lại riêng.
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: _name.isEmpty ? 'Đặt món' : _name,
    theme: buildPosTheme(_color),
    home: ShopScreen(
      api: _api,
      store: _store,
      name: _name,
      logoUrl: _logo,
      tableToken: widget.tableToken,
    ),
  );
}
