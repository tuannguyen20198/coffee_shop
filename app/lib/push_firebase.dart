// Bản thật của PushTokenSource: Firebase Cloud Messaging (gói firebase_core, firebase_messaging).
// Android: cấu hình đọc từ android/app/google-services.json; iOS: ios/Runner/GoogleService-Info.plist
// (cả hai đã chặn Git). iPhone thật chỉ nhận được khi có khóa APNs (tài khoản Apple trả phí);
// máy ảo iPhone thử phần app bằng `xcrun simctl push`.
// Không bao giờ in mã điện thoại ra nhật ký.
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'push_tokens.dart';

/// null = nền tảng này chưa có thông báo đẩy (web, máy tính).
PushTokenSource? platformPushTokenSource() {
  if (kIsWeb) return null;
  return switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => FirebasePushTokenSource(),
    _ => null,
  };
}

/// Nhớ đã nhắc "tắt thông báo" trong két sắt của máy (cùng chỗ cất phiên đăng nhập).
class SecurePushHintStore implements PushHintStore {
  SecurePushHintStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'caphego.push_hint_shown';
  final FlutterSecureStorage _storage;

  @override
  Future<bool> wasShown() async {
    try {
      return await _storage.read(key: _key) == '1';
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> markShown() async {
    try {
      await _storage.write(key: _key, value: '1');
    } catch (_) {
      // Không ghi được: lần mở app sau có thể nhắc lại, không sao.
    }
  }
}

/// Kênh thông báo Android cho "đơn sẵn sàng". Server gửi kèm cùng mã kênh này, nên lúc app đóng / chạy nền
/// thông báo cũng vào kênh này (nếu app đã mở ít nhất một lần để tạo kênh).
const AndroidNotificationChannel orderReadyChannel = AndroidNotificationChannel(
  'order_ready',
  'Đơn sẵn sàng',
  description: 'Báo khi đơn của bạn đã pha xong, đến quầy lấy được',
  importance: Importance.high,
);

class FirebasePushTokenSource implements PushTokenSource {
  Future<FirebaseMessaging>? _ready;
  final _local = FlutterLocalNotificationsPlugin();

  // Mã đơn khách bấm: từ thông báo Firebase (app chạy nền) và từ thông báo app tự hiện (app đang mở).
  final _opened = StreamController<String>.broadcast();
  String? _launchedFromLocal;

  @override
  String get platform => _isIOS ? 'ios' : 'android';

  bool get _isIOS => defaultTargetPlatform == TargetPlatform.iOS;

  // Mở Firebase và bộ hiện thông báo một lần, lúc app khởi động (main.dart nghe openedOrders ngay).
  Future<FirebaseMessaging> _messaging() => _ready ??= () async {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    final messaging = FirebaseMessaging.instance;
    await _setUpLocalNotifications();
    // iOS: app đang mở thì để hệ điều hành tự hiện thông báo (bấm vào đi qua onMessageOpenedApp).
    if (_isIOS) {
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
    }
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      final code = orderCodeFromPushData(message.data);
      if (code != null) _opened.add(code);
    });
    // App đang mở trên Android: Firebase không tự hiện → app tự hiện bằng flutter_local_notifications.
    FirebaseMessaging.onMessage.listen((message) {
      if (_isIOS) return; // iOS đã tự hiện ở trên, tránh hiện hai lần
      final notice = foregroundNoticeFor(
        title: message.notification?.title,
        body: message.notification?.body,
        data: message.data,
      );
      if (notice != null) unawaited(_show(notice));
    });
    return messaging;
  }();

  Future<void> _setUpLocalNotifications() async {
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // Không xin quyền ở đây: chỉ xin sau khi khách đăng nhập (requestPermission).
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        final code = response.payload;
        if (code != null && code.isNotEmpty) _opened.add(code);
      },
    );
    await _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(orderReadyChannel);
    // App bị tắt hẳn rồi khách bấm thông báo app đã tự hiện trước đó.
    final launch = await _local.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _launchedFromLocal = launch?.notificationResponse?.payload;
    }
  }

  Future<void> _show(ForegroundNotice notice) => _local.show(
    id: notice.id,
    title: notice.title,
    body: notice.body,
    payload: notice.orderCode,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        orderReadyChannel.id,
        orderReadyChannel.name,
        channelDescription: orderReadyChannel.description,
        importance: Importance.high,
        priority: Priority.high,
      ),
    ),
  );

  @override
  Future<bool> requestPermission() async {
    final messaging = await _messaging();
    // Android 13 trở lên: hiện hộp hỏi quyền (hệ điều hành chỉ hỏi lại khi khách chưa chọn "Không cho phép" hẳn).
    final settings = await messaging.requestPermission();
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  @override
  Future<String?> getToken() async {
    final messaging = await _messaging();
    // Dùng mã FCM thông thường (server gửi bằng firebase-admin sendEachForMulticast).
    // Cách mới register()/onRegistered cấp mã FID, phải bật cờ riêng trong AndroidManifest và đổi cách gửi
    // ở server; khi chuyển thì đổi cả hai bên cùng lúc.
    // ignore: deprecated_member_use
    return messaging.getToken();
  }

  @override
  Stream<String> get onTokenRefresh async* {
    final messaging = await _messaging();
    // ignore: deprecated_member_use
    yield* messaging.onTokenRefresh;
  }

  // Thông báo có ô `notification` nên Android tự hiện khi app đóng hoặc chạy nền (không cần code chạy nền).
  @override
  Stream<String> get openedOrders async* {
    await _messaging();
    yield* _opened.stream;
  }

  @override
  Future<String?> initialOpenedOrder() async {
    final messaging = await _messaging();
    final message = await messaging.getInitialMessage();
    final code = message == null ? null : orderCodeFromPushData(message.data);
    return code ?? _launchedFromLocal;
  }
}
