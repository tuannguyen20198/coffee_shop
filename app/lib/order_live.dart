// Kênh báo tin trực tiếp của một đơn (docs/api.md mục "Báo tin trực tiếp"):
// ws://<máy chủ>/api/v1/orders/{order_code}/live, vé ngắn gửi ở header lúc bắt tay.
// - Mỗi lần nối (cả nối lại) server gửi ngay trạng thái hiện tại, rồi gửi tiếp mỗi lần đơn đổi.
// - Kênh đóng / đứt: nối lại, chờ tăng dần 1, 2, 4… tối đa 30 giây.
// - Vé bị từ chối (bắt tay 401, hoặc server đóng kênh 4401 khi vé hết hạn): đổi vé rồi nối lại ngay.
// - Dừng hẳn khi: đơn đã nhận / đã hủy (không còn đổi nữa), server báo 403 / 404, hoặc đã đăng xuất.
import 'dart:async';
import 'dart:convert';

import 'api_client.dart';
import 'live_socket.dart';
import 'order.dart';

/// Tình trạng kênh, để màn hiện một dòng nhỏ.
enum LiveState {
  /// Đang nối (lần đầu hoặc nối lại).
  connecting,

  /// Đã nối: quán đổi trạng thái là app biết ngay.
  live,

  /// Đứt, đang chờ để nối lại.
  offline,

  /// Không nối nữa (đơn xong, bị từ chối, đã đăng xuất, hoặc màn đã đóng).
  stopped,
}

/// Mã đóng kênh server dùng khi vé hết hạn.
const int liveCloseTokenExpired = 4401;

/// Địa chỉ kênh của một đơn, suy từ địa chỉ API: http → ws, https → wss.
Uri orderLiveUri(String apiBaseUrl, String orderCode) {
  final base = Uri.parse(apiBaseUrl);
  return base.replace(
    scheme: base.scheme == 'https' ? 'wss' : 'ws',
    path: '${base.path}/orders/${Uri.encodeComponent(orderCode)}/live',
  );
}

/// Đọc một tin server gửi xuống; tin của đơn khác hoặc loại tin lạ thì bỏ qua (null).
OrderStatus? parseLiveMessage(String raw, String orderCode) {
  try {
    if (jsonDecode(raw)
        case {
          'type': 'order_status',
          'data': {
            'order_code': final String code,
            'status': final String status,
          },
        }
        when code == orderCode) {
      return OrderStatus.fromCode(status);
    }
  } on FormatException {
    // Không phải JSON: bỏ qua.
  }
  return null;
}

/// Chờ trước lần nối lại thứ [attempt] (tính từ 1): 1, 2, 4, 8, 16, 30, 30… giây.
Duration liveBackoff(int attempt) {
  final seconds = 1 << (attempt - 1).clamp(0, 5);
  return Duration(seconds: seconds > 30 ? 30 : seconds);
}

class OrderLiveChannel {
  OrderLiveChannel({
    required this.api,
    required this.connector,
    required this.orderCode,
    required this.onStatus,
    this.onState,
  });

  final ApiClient api;
  final LiveConnector connector;
  final String orderCode;

  /// Gọi mỗi khi server báo trạng thái (lúc mới nối và mỗi lần đổi).
  final void Function(OrderStatus status) onStatus;
  final void Function(LiveState state)? onState;

  LiveState _state = LiveState.connecting;
  LiveState get state => _state;

  LiveSocket? _socket;
  StreamSubscription<String>? _sub;
  Timer? _retry;
  int _failures = 0;
  bool _forceRefresh = false;

  /// Đã thử đổi vé sau một lần bắt tay 401 mà vẫn 401: không đổi vé liên tục nữa, chỉ chờ rồi thử lại.
  bool _refreshedAfterReject = false;

  void start() => unawaited(_connect());

  /// Đóng kênh, không nối lại nữa (màn đóng).
  Future<void> dispose() async {
    _setState(LiveState.stopped);
    await _drop();
  }

  bool get _stopped => _state == LiveState.stopped;

  void _setState(LiveState next) {
    if (_state == next || _state == LiveState.stopped) return;
    _state = next;
    onState?.call(next);
  }

  Future<void> _drop() async {
    _retry?.cancel();
    _retry = null;
    // Đóng kênh ngay (không chờ hủy nghe xong), rồi mới chờ cả hai.
    final socket = _socket;
    _socket = null;
    final closing = socket?.close();
    final sub = _sub;
    _sub = null;
    await sub?.cancel();
    await closing;
  }

  Future<void> _connect() async {
    if (_stopped) return;
    _setState(LiveState.connecting);
    final String? token;
    try {
      token = await api.freshAccessToken(force: _forceRefresh);
    } on ApiException {
      return _scheduleRetry(); // mất mạng lúc đổi vé
    }
    _forceRefresh = false;
    if (_stopped) return;
    if (token == null) {
      _setState(LiveState.stopped); // đã đăng xuất / phiên hết
      return;
    }

    final LiveSocket socket;
    try {
      socket = await connector(orderLiveUri(api.baseUrl, orderCode), token);
    } on LiveRejected catch (e) {
      if (_stopped) return;
      if (e.status == 401 && !_refreshedAfterReject) {
        _refreshedAfterReject = true;
        _forceRefresh = true;
        return unawaited(_connect());
      }
      // 403 (không phải khách) / 404 (đơn không có hoặc không phải của mình): nối lại cũng vậy.
      if (e.status == 403 || e.status == 404) {
        return _setState(LiveState.stopped);
      }
      return _scheduleRetry();
    } catch (_) {
      return _scheduleRetry(); // mất mạng, server tắt, quá giờ chờ
    }
    if (_stopped) {
      await socket.close();
      return;
    }

    _socket = socket;
    _failures = 0;
    _refreshedAfterReject = false;
    _setState(LiveState.live);
    _sub = socket.messages.listen(
      (raw) {
        final status = parseLiveMessage(raw, orderCode);
        if (status == null || _stopped) return;
        onStatus(status);
        // Đơn đã nhận / đã hủy: không còn đổi nữa, đóng kênh cho đỡ tốn pin.
        if (status == OrderStatus.pickedUp || status == OrderStatus.cancelled) {
          unawaited(dispose());
        }
      },
      onDone: () => _onClosed(socket),
      cancelOnError: true,
      onError: (Object _) => _onClosed(socket),
    );
  }

  void _onClosed(LiveSocket socket) {
    if (_stopped || !identical(socket, _socket)) return;
    _socket = null;
    _sub = null;
    if (socket.closeCode == liveCloseTokenExpired) {
      // Vé hết hạn giữa chừng: đổi vé rồi nối lại ngay, lần nối lại có trạng thái mới nhất.
      _forceRefresh = true;
      unawaited(_connect());
      return;
    }
    _scheduleRetry();
  }

  void _scheduleRetry() {
    if (_stopped) return;
    _failures++;
    _setState(LiveState.offline);
    _retry?.cancel();
    _retry = Timer(liveBackoff(_failures), () => unawaited(_connect()));
  }
}
