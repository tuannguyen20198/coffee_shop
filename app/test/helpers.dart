// Dùng chung cho test: máy chủ giả, phiên mẫu, màn 360 px như điện thoại nhỏ.
import 'dart:async';
import 'dart:convert';

import 'package:caphe_go/api_client.dart';
import 'package:caphe_go/auth_controller.dart';
import 'package:caphe_go/session.dart';
import 'package:caphe_go/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

/// Máy chủ giả chỉ trả {"data":{"status":"ok"}} cho mọi đường dẫn.
http.Client okServer() =>
    MockClient((_) async => http.Response('{"data":{"status":"ok"}}', 200));

/// Phiên mẫu: vé ngắn còn hạn 15 phút.
Session sampleSession({
  String access = 'access-1',
  String refresh = 'refresh-1',
  DateTime? expiresAt,
  String email = 'lan@example.com',
  String role = 'customer',
}) => Session(
  accessToken: access,
  accessExpiresAt: expiresAt ?? DateTime.now().add(const Duration(minutes: 15)),
  refreshToken: refresh,
  user: SessionUser(id: 7, email: email, role: role),
);

/// Màn rộng 360 px (điện thoại nhỏ).
void usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(360 * 3, 740 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Bọc một widget trong MaterialApp có theme của app (sáng hoặc tối).
Widget themed(Widget child, {Brightness brightness = Brightness.light}) =>
    MaterialApp(
      theme: buildAppTheme(brightness),
      home: Scaffold(body: child),
    );

/// AuthController đã đăng nhập sẵn, cho test một màn riêng lẻ.
Future<AuthController> signedInAuth([http.Client? client]) async {
  final auth = AuthController(
    ApiClient(
      httpClient: client ?? okServer(),
      store: MemorySessionStore(sampleSession()),
    ),
  );
  await auth.restore();
  return auth;
}

// ---------- Thực đơn mẫu (giống dữ liệu mẫu của server: size L +10.000 đ) ----------

Map<String, Object?> option(
  int id,
  String name, {
  int delta = 0,
  bool isDefault = false,
}) => {'id': id, 'name': name, 'price_delta': delta, 'is_default': isDefault};

Map<String, Object?> drinkOptions({bool withDefaults = true}) => {
  'size': [
    option(28, 'M', isDefault: withDefaults),
    option(29, 'L', delta: 10000),
  ],
  'ice': [
    option(25, 'Không đá'),
    option(26, 'Ít đá'),
    option(27, 'Đá bình thường', isDefault: withDefaults),
  ],
  'sugar': [
    option(30, 'Không đường'),
    option(31, 'Ít đường'),
    option(32, 'Đường bình thường', isDefault: withDefaults),
  ],
};

const Map<String, Object?> noOptions = {'size': [], 'ice': [], 'sugar': []};

Map<String, Object?> product(
  int id,
  String name,
  int price, {
  Map<String, Object?>? options,
  String? description,
}) => {
  'id': id,
  'name': name,
  'description': description,
  'image_url': null,
  'price': price,
  'options': options ?? drinkOptions(),
};

List<Map<String, Object?>> sampleMenu() => [
  {
    'id': 1,
    'name': 'Cà phê',
    'products': [
      product(2, 'Cà phê sữa đá', 29000),
      product(3, 'Bạc xỉu', 32000),
    ],
  },
  {
    'id': 4,
    'name': 'Bánh',
    'products': [product(19, 'Bánh tiramisu', 35000, options: noOptions)],
  },
];

Map<int, Map<String, Object?>> sampleProducts() => {
  2: {
    ...product(
      2,
      'Cà phê sữa đá',
      29000,
      description: 'Cà phê phin với sữa đặc.',
    ),
    'category': {'id': 1, 'name': 'Cà phê'},
    'is_available': true,
  },
  3: {
    ...product(3, 'Bạc xỉu', 32000),
    'category': {'id': 1, 'name': 'Cà phê'},
    'is_available': true,
  },
  7: {
    ...product(7, 'Trà vải', 35000),
    'category': {'id': 2, 'name': 'Trà'},
    'is_available': false,
  },
  8: {
    ...product(
      8,
      'Trà sen vàng',
      39000,
      options: drinkOptions(withDefaults: false),
    ),
    'category': {'id': 2, 'name': 'Trà'},
    'is_available': true,
  },
  19: {
    ...product(19, 'Bánh tiramisu', 35000, options: noOptions),
    'category': {'id': 4, 'name': 'Bánh'},
    'is_available': true,
  },
};

/// Máy chủ giả làm đúng các việc đăng nhập theo docs/api.md (việc 1–4), xóa tài khoản (việc 6), GET /health cần vé,
/// thực đơn (việc 7), tạm tính giỏ kèm mã giảm giá (việc 8), đặt đơn (việc 9), lịch sử đơn (việc 10, chia trang), xem và hủy đơn (việc 11, 12),
/// xem một món (việc 23).
/// Ghi lại mọi lần gọi để test xem app gửi gì.
class FakeAuthServer {
  FakeAuthServer({this.validCode = '123456'});

  final String validCode;
  final List<http.Request> requests = [];

  /// Đặt để làm server "mất mạng" (ném lỗi) cho mọi lần gọi.
  bool offline = false;

  /// Đặt để giữ câu trả lời lại (thử khóa nút trong lúc chờ).
  Completer<void>? hold;

  /// Mã đã hết hạn (OTP_EXPIRED) dù nhập đúng.
  bool codeExpired = false;

  /// Đã xin mã quá 5 lần trong 15 phút (OTP_RATE_LIMITED).
  bool rateLimited = false;

  /// Vé ngắn server còn nhận; vé khác bị 401 UNAUTHENTICATED.
  final Set<String> validAccess = {};

  /// Vé dài server còn nhận; dùng rồi thì bị thu hồi.
  final Set<String> validRefresh = {};

  /// Thực đơn trả ở GET /menu (việc 7). Đặt `[]` để thử thực đơn trống.
  List<Map<String, Object?>> menu = sampleMenu();

  /// Món trả ở GET /menu/products/{id} (việc 23), kể cả món tạm hết.
  Map<int, Map<String, Object?>> products = sampleProducts();

  /// Mã giảm giá server nhận ở việc 8: mã → số tiền giảm (đồng). Mã khác: VOUCHER_INVALID.
  Map<String, int> vouchers = {'GIAM20K': 20000};

  /// Mã đã hết hạn (VOUCHER_INVALID, reason expired).
  Set<String> expiredVouchers = {'HETHAN10'};

  /// Món server báo đã hết khi tạm tính / đặt đơn (PRODUCT_UNAVAILABLE).
  Set<int> unavailable = {};

  /// Lỗi trả cho lần đặt đơn kế tiếp (rồi tự xóa): (HTTP, code, message, details).
  (int, String, String, Map<String, Object?>?)? nextOrderError;

  /// Tài khoản đã bị xóa (việc 6).
  bool accountDeleted = false;

  /// Mã điện thoại đã đăng ký (việc 25) → nền tảng. Việc 26 xóa khỏi đây.
  final Map<String, String> pushTokens = {};

  /// Chủ quán chốt "chặn xóa khi còn đơn chưa xong": việc 6 trả 409 ACCOUNT_HAS_OPEN_ORDERS.
  bool blockDelete = false;

  /// Lần xóa kế tiếp: server xóa xong thì "mất mạng" trước khi trả lời.
  bool dropDeleteResponse = false;

  /// Lần đặt kế tiếp: server tạo đơn xong thì "mất mạng" trước khi trả lời.
  bool dropOrderResponse = false;

  /// Đơn đã tạo theo `request_id` (việc 9): gửi lại cùng mã trả đúng đơn cũ.
  final Map<String, Map<String, Object?>> ordersByRequestId = {};

  /// Đơn theo mã đơn (việc 11, 12). Test đặt sẵn đơn mẫu bằng [sampleOrder].
  final Map<String, Map<String, Object?>> ordersByCode = {};

  /// Đường dẫn trả lỗi 500 (thử trạng thái lỗi). Xóa khỏi tập để "server chạy lại".
  final Set<String> failing = {};

  int _attemptsLeft = 5;
  int _serial = 0;

  /// Bắt đầu với một phiên đang hợp lệ ở server.
  void accept(Session s) {
    validAccess.add(s.accessToken);
    validRefresh.add(s.refreshToken);
  }

  late final http.Client client = MockClient(_handle);

  bool _authorized(http.Request request) => validAccess.contains(
    (request.headers['authorization'] ?? '').replaceFirst('Bearer ', ''),
  );

  Iterable<http.Request> to(String path) =>
      requests.where((r) => r.url.path.endsWith(path));

  Future<http.Response> _handle(http.Request request) async {
    requests.add(request);
    if (hold != null) await hold!.future;
    if (offline) throw http.ClientException('Connection refused');
    final path = request.url.path.replaceFirst('/api/v1', '');
    if (failing.contains(path)) {
      return _error(
        500,
        'INTERNAL_ERROR',
        'Máy chủ đang gặp sự cố, bạn thử lại sau nhé.',
      );
    }
    final body = request.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;

    switch ((request.method, path)) {
      case ('POST', '/auth/otp'):
        if (rateLimited) {
          return _error(
            429,
            'OTP_RATE_LIMITED',
            'Bạn đã xin mã quá 5 lần trong 15 phút, thử lại sau 12 phút nhé.',
          );
        }
        _attemptsLeft = 5;
        return _ok({'message': 'Nếu email hợp lệ, mã đã được gửi.'});
      case ('POST', '/auth/otp/verify'):
        if (codeExpired) {
          return _error(
            400,
            'OTP_EXPIRED',
            'Mã đã hết hạn, bạn bấm gửi lại mã nhé.',
          );
        }
        if (body['code'] != validCode) {
          _attemptsLeft--;
          return _error(
            400,
            'OTP_WRONG',
            'Mã không đúng, bạn còn $_attemptsLeft lần thử.',
          );
        }
        return _ok({
          ..._issue(),
          'user': {'id': 7, 'email': body['email'], 'role': 'customer'},
        });
      case ('POST', '/auth/refresh'):
        if (!validRefresh.remove(body['refresh_token'])) {
          return _error(
            401,
            'REFRESH_INVALID',
            'Phiên đăng nhập đã hết, bạn đăng nhập lại nhé.',
          );
        }
        return _ok(_issue());
      case ('POST', '/auth/logout'):
        validRefresh.remove(body['refresh_token']);
        return _ok({'logged_out': true});
      case ('DELETE', '/me'):
        final auth = request.headers['authorization'] ?? '';
        if (!validAccess.contains(auth.replaceFirst('Bearer ', ''))) {
          return _error(401, 'UNAUTHENTICATED', 'Bạn cần đăng nhập lại.');
        }
        if (blockDelete) {
          return _error(
            409,
            'ACCOUNT_HAS_OPEN_ORDERS',
            'Bạn còn đơn chưa nhận, nhận xong rồi xóa tài khoản nhé.',
          );
        }
        // Như server: hủy mọi vé của khách.
        accountDeleted = true;
        validAccess.clear();
        validRefresh.clear();
        if (dropDeleteResponse) {
          dropDeleteResponse = false;
          throw http.ClientException('Connection reset');
        }
        return _ok({'deleted': true});
      case ('PUT', '/me/push-tokens'):
        if (!_authorized(request)) {
          return _error(401, 'UNAUTHENTICATED', 'Bạn cần đăng nhập lại.');
        }
        pushTokens[body['token'] as String] = body['platform'] as String;
        return _ok({'registered': true});
      case ('DELETE', final p) when p.startsWith('/me/push-tokens/'):
        if (!_authorized(request)) {
          return _error(401, 'UNAUTHENTICATED', 'Bạn cần đăng nhập lại.');
        }
        pushTokens.remove(
          Uri.decodeComponent(p.substring('/me/push-tokens/'.length)),
        );
        return _ok({'removed': true});
      case ('GET', '/health'):
        final auth = request.headers['authorization'];
        if (auth != null &&
            !validAccess.contains(auth.replaceFirst('Bearer ', ''))) {
          return _error(401, 'UNAUTHENTICATED', 'Bạn cần đăng nhập lại.');
        }
        return _ok({'status': 'ok'});
      case ('POST', '/orders/quote'):
        return _quote(body);
      case ('POST', '/orders'):
        final response = _placeOrder(body);
        if (dropOrderResponse) {
          // Server đã tạo đơn nhưng câu trả lời không tới được app.
          dropOrderResponse = false;
          throw http.ClientException('Connection reset');
        }
        return response;
      case ('GET', '/orders'):
        return _history(request.url.queryParameters);
      case ('GET', final p) when p.startsWith('/orders/'):
        final order = ordersByCode[Uri.decodeComponent(p.substring(8))];
        if (order == null) return _orderNotFound();
        return _ok(order);
      case ('POST', final p)
          when p.startsWith('/orders/') && p.endsWith('/cancel'):
        return _cancel(Uri.decodeComponent(p.substring(8, p.length - 7)));
      case ('GET', '/menu'):
        return _ok({'categories': menu});
      case ('GET', final p) when p.startsWith('/menu/products/'):
        final product = products[int.tryParse(p.split('/').last)];
        if (product == null) {
          return _error(404, 'PRODUCT_NOT_FOUND', 'Không tìm thấy món này.');
        }
        return _ok(product);
      default:
        return _error(404, 'NOT_FOUND', 'Không tìm thấy.');
    }
  }

  // Việc 8: giá = giá món + tiền cộng của tùy chọn (như server thật), rồi trừ mã giảm giá.
  http.Response _quote(Map<String, dynamic> body) {
    final items = (body['items'] as List).cast<Map<String, dynamic>>();
    final gone = [
      for (final i in items)
        if (unavailable.contains(i['product_id'])) i['product_id'],
    ];
    if (gone.isNotEmpty) {
      return _error(
        409,
        'PRODUCT_UNAVAILABLE',
        'Có món trong giỏ đã hết, bạn bỏ ra rồi đặt lại nhé.',
        {'product_ids': gone},
      );
    }
    final lines = [
      for (final i in items)
        () {
          final p = products[i['product_id']]!;
          final opts = (p['options'] as Map<String, Object?>).values
              .expand((l) => l as List)
              .cast<Map<String, Object?>>();
          final unit =
              (p['price'] as int) +
              [
                for (final o in opts)
                  if ((i['option_ids'] as List).contains(o['id']))
                    o['price_delta'] as int,
              ].fold(0, (a, b) => a + b);
          final qty = i['quantity'] as int;
          return {
            'product_id': i['product_id'],
            'unit_price': unit,
            'quantity': qty,
            'line_total': unit * qty,
          };
        }(),
    ];
    final subtotal = lines.fold(0, (a, l) => a + (l['line_total'] as int));
    final code = (body['voucher_code'] as String?)?.trim().toUpperCase();
    var discount = 0;
    if (code != null) {
      if (expiredVouchers.contains(code)) {
        return _error(
          409,
          'VOUCHER_INVALID',
          'Mã giảm giá đã hết hạn hoặc chưa tới ngày dùng.',
          {'reason': 'expired'},
        );
      }
      final value = vouchers[code];
      if (value == null) {
        return _error(409, 'VOUCHER_INVALID', 'Không có mã giảm giá này.', {
          'reason': 'not_found',
        });
      }
      discount = value < subtotal ? value : subtotal;
    }
    return _ok({
      'items': lines,
      'subtotal': subtotal,
      'voucher_code': code,
      'voucher_discount': discount,
      'points_used': 0,
      'points_discount': 0,
      'total': subtotal - discount,
    });
  }

  // Việc 9: kiểm như server thật (không nhận ô giá/tiền, giờ lấy có múi giờ, ghi chú ≤ 200),
  // tính tiền như việc 8, cùng request_id → đơn cũ (200).
  http.Response _placeOrder(Map<String, dynamic> body) {
    final money = body.keys.where(
      (k) => RegExp('price|total|discount|amount').hasMatch(k),
    );
    if (money.isNotEmpty) {
      return _error(400, 'VALIDATION_FAILED', 'Thông tin gửi lên chưa đúng.', {
        'fields': {
          for (final k in money)
            k: 'App không gửi giá hay tiền; server tự tính từ thực đơn.',
        },
      });
    }
    final err = nextOrderError;
    if (err != null) {
      nextOrderError = null;
      return _error(err.$1, err.$2, err.$3, err.$4);
    }
    final requestId = body['request_id'] as String;
    final existing = ordersByRequestId[requestId];
    if (existing != null) return _ok(existing, 200);

    final priced = _quote(body);
    if (priced.statusCode != 200) return priced;
    final q =
        (jsonDecode(utf8.decode(priced.bodyBytes)) as Map)['data']
            as Map<String, dynamic>;
    final code =
        'CPG-${(ordersByRequestId.length + 7).toString().padLeft(4, '0')}';
    final vietqr = body['payment_method'] == 'vietqr';
    final order = <String, Object?>{
      'order_code': code,
      'status': 'placed',
      'payment_method': body['payment_method'],
      'payment_status': vietqr ? 'unpaid' : 'not_required',
      'payment_deadline': vietqr ? '2026-12-19T08:15:00+07:00' : null,
      'vietqr': vietqr
          ? {'amount': q['total'], 'transfer_content': code}
          : null,
      'pickup_at': body['pickup_at'],
      'items': q['items'],
      'subtotal': q['subtotal'],
      'voucher_code': q['voucher_code'],
      'voucher_discount': q['voucher_discount'],
      'points_used': 0,
      'points_discount': 0,
      'total': q['total'],
      'note': body['note'],
      'created_at': '2026-12-19T08:00:00+07:00',
    };
    ordersByRequestId[requestId] = order;
    ordersByCode[code] = order;
    return _ok(order, 201);
  }

  // Việc 10: đơn mới thêm sau cùng được coi là mới nhất (đứng đầu); trả `meta` như server.
  http.Response _history(Map<String, String> query) {
    final page = int.parse(query['page'] ?? '1');
    final perPage = int.parse(query['per_page'] ?? '20');
    final all = ordersByCode.values.toList().reversed.toList();
    final slice = all.skip((page - 1) * perPage).take(perPage);
    return http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'data': [
            for (final o in slice)
              {
                'order_code': o['order_code'],
                'status': o['status'],
                'payment_status': o['payment_status'],
                'pickup_at': o['pickup_at'],
                'total': o['total'],
                'item_count': (o['items']! as List).fold<int>(
                  0,
                  (sum, i) => sum + ((i as Map)['quantity'] as int),
                ),
                'created_at': o['created_at'],
              },
          ],
          'meta': {
            'page': page,
            'per_page': perPage,
            'total': all.length,
            'has_next': page * perPage < all.length,
          },
        }),
      ),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }

  static http.Response _orderNotFound() =>
      _error(404, 'ORDER_NOT_FOUND', 'Không tìm thấy đơn này.');

  // Việc 12: luật hủy như server (checkCancellable): chỉ đơn "placed"; hủy lại trả đơn đã hủy.
  http.Response _cancel(String code) {
    final order = ordersByCode[code];
    if (order == null) return _orderNotFound();
    switch (order['status']) {
      case 'placed':
        order
          ..['status'] = 'cancelled'
          ..['cancel_reason'] = 'customer';
      case 'preparing' || 'ready':
        return _error(
          409,
          'ORDER_ALREADY_PREPARING',
          'Quán đã bắt đầu pha, không hủy được nữa.',
        );
      case 'picked_up':
        return _error(
          409,
          'ORDER_NOT_CANCELLABLE',
          'Đơn đã nhận rồi, không hủy được.',
        );
    }
    return _ok(order);
  }

  Map<String, String> _issue() {
    _serial++;
    final access = 'access-new-$_serial';
    final refresh = 'refresh-new-$_serial';
    validAccess.add(access);
    validRefresh.add(refresh);
    return {
      'access_token': access,
      'access_expires_at': DateTime.now()
          .add(const Duration(minutes: 15))
          .toIso8601String(),
      'refresh_token': refresh,
    };
  }

  static http.Response _ok(Object data, [int status = 200]) =>
      http.Response.bytes(
        utf8.encode(jsonEncode({'data': data})),
        status,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );

  static http.Response _error(
    int status,
    String code,
    String message, [
    Map<String, Object?>? details,
  ]) => http.Response.bytes(
    utf8.encode(
      jsonEncode({
        'error': {'code': code, 'message': message, 'details': ?details},
      }),
    ),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

/// Đơn mẫu như việc 11 trả: 2 Cà phê muối (M · Ít đá · Ít đường) + 1 Bánh tiramisu, GIAM20K, tiền mặt.
Map<String, Object?> sampleOrder({
  String code = 'CPG-0007',
  String status = 'placed',
  String paymentMethod = 'cash',
  String? paidAt,
  String? paymentDeadline,
  String pickupAt = '2026-12-19T08:30:00+07:00',
  String? cancelReason,
  int pointsUsed = 0,
  String? note,
  List<Map<String, Object?>>? items,
  String createdAt = '2026-12-19T07:55:00+07:00',
}) => {
  'order_code': code,
  'status': status,
  'payment_method': paymentMethod,
  'payment_status': paymentMethod == 'cash'
      ? 'not_required'
      : (paidAt == null ? 'unpaid' : 'paid'),
  'payment_deadline': paymentDeadline,
  'paid_at': paidAt,
  'vietqr': paymentMethod == 'vietqr'
      ? {'amount': 85000 - pointsUsed * 1000, 'transfer_content': code}
      : null,
  'pickup_at': pickupAt,
  'items': items ?? sampleOrderItems(),
  'subtotal': 105000,
  'voucher_code': 'GIAM20K',
  'voucher_discount': 20000,
  'points_used': pointsUsed,
  'points_discount': pointsUsed * 1000,
  'total': 85000 - pointsUsed * 1000,
  'note': note,
  'cancel_reason': cancelReason,
  'created_at': createdAt,
};

/// Một dòng món trong đơn (việc 11): tùy chọn chỉ có nhóm + tên.
Map<String, Object?> orderItem(
  int productId,
  String name, {
  Map<String, String> options = const {},
  int quantity = 1,
  int unitPrice = 35000,
}) => {
  'product_id': productId,
  'product_name': name,
  'options': [
    for (final e in options.entries) {'group': e.key, 'name': e.value},
  ],
  'unit_price': unitPrice,
  'quantity': quantity,
  'line_total': unitPrice * quantity,
};

/// Món của [sampleOrder]: 2 Cà phê muối (M · Ít đá · Ít đường) + 1 Bánh tiramisu.
List<Map<String, Object?>> sampleOrderItems() => [
  orderItem(
    4,
    'Cà phê muối',
    options: {'size': 'M', 'ice': 'Ít đá', 'sugar': 'Ít đường'},
    quantity: 2,
  ),
  orderItem(19, 'Bánh tiramisu'),
];
