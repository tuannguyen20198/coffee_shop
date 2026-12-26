// Trang đặt món cho khách của quán cơm tấm TÁM TÁM BỒNG (không đăng nhập, nhận tại quán).
// Chạy: flutter run -t lib/main_shop.dart. Bản web: scripts/build-web.sh.
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'session.dart';
import 'shop/order_store.dart';
import 'shop/shop_screen.dart';
import 'theme.dart';
import 'web_api_url.dart';

void main() => runApp(const ShopApp());

class ShopApp extends StatelessWidget {
  const ShopApp({super.key, this.api, this.store});
  final ApiClient? api;
  final OrderStore? store;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'TÁM TÁM BỒNG',
    theme: buildPosTheme(),
    home: ShopScreen(
      api:
          api ??
          // Khách không có phiên đăng nhập: không gửi vé nào.
          ApiClient(
            httpClient: http.Client(),
            store: MemorySessionStore(),
            baseUrl: webAwareApiUrl(),
          ),
      store: store ?? DeviceOrderStore(),
    ),
  );
}
