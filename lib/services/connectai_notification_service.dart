
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../firebase_options.dart';
import '../screens/notification_screen.dart';

// Navigator dùng chung toàn ứng dụng.
final GlobalKey<NavigatorState> connectAINavigatorKey =
GlobalKey<NavigatorState>();

// Xử lý thông báo khi ứng dụng chạy nền.
@pragma('vm:entry-point')
Future<void> connectAIBackgroundMessageHandler(
    RemoteMessage message,
    ) async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }

  debugPrint(
    'ConnectAI nhận thông báo nền: ${message.messageId}',
  );
}

class ConnectAINotificationService {
  ConnectAINotificationService._();

  static final ConnectAINotificationService instance =
  ConnectAINotificationService._();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  final FlutterLocalNotificationsPlugin _localNotifications =
  FlutterLocalNotificationsPlugin();

  static const AndroidNotificationChannel _channel =
  AndroidNotificationChannel(
    'connectai_notifications',
    'ConnectAI Notifications',
    description: 'Thông báo lượt thích và bình luận trên ConnectAI',
    importance: Importance.max,
    playSound: true,
  );

  bool _initialized = false;

  String? _latestInstallationId;

  // KHỞI TẠO HỆ THỐNG THÔNG BÁO.
  Future<void> initialize() async {
    if (_initialized) return;

    // Đăng ký xử lý thông báo nền.
    FirebaseMessaging.onBackgroundMessage(
      connectAIBackgroundMessageHandler,
    );

    // Xin quyền thông báo.
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    debugPrint(
      'ConnectAI notification permission: '
          '${settings.authorizationStatus}',
    );

    // Khởi tạo local notifications.
    const AndroidInitializationSettings androidSettings =
    AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initializationSettings =
    InitializationSettings(
      android: androidSettings,
    );

    await _localNotifications.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: (response) {
        _openNotificationScreen();
      },
    );

    // Tạo kênh thông báo Android.
    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    await androidPlugin?.createNotificationChannel(_channel);

    // Xin quyền thông báo Android 13+.
    await androidPlugin?.requestNotificationsPermission();

    // Nhận thông báo khi ứng dụng đang mở.
    FirebaseMessaging.onMessage.listen(
      _showForegroundNotification,
      onError: (error) {
        debugPrint('FCM foreground error: $error');
      },
    );

    // Người dùng nhấn thông báo khi ứng dụng chạy nền.
    FirebaseMessaging.onMessageOpenedApp.listen(
          (message) {
        _openNotificationScreen();
      },
      onError: (error) {
        debugPrint('FCM opened app error: $error');
      },
    );

    // Lắng nghe Firebase Installation ID mới.
    // Phải đăng ký listener trước khi gọi register().
    _messaging.onRegistered.listen(
          (installationId) async {
        debugPrint(
          'ConnectAI FCM Installation ID: $installationId',
        );

        _latestInstallationId = installationId;

        final user = FirebaseAuth.instance.currentUser;

        if (user != null) {
          await _saveInstallationId(
            user.uid,
            installationId,
          );
        }
      },
      onError: (error) {
        debugPrint('FCM registration error: $error');
      },
    );

    // Theo dõi trạng thái đăng nhập.
    FirebaseAuth.instance.authStateChanges().listen(
          (user) async {
        if (user == null) return;

        final installationId = _latestInstallationId;

        if (installationId != null && installationId.isNotEmpty) {
          await _saveInstallationId(
            user.uid,
            installationId,
          );
        }
      },
      onError: (error) {
        debugPrint('Auth state listener error: $error');
      },
    );

    _initialized = true;

    // Đăng ký thiết bị với Firebase Messaging.
    try {
      await _messaging.register();

      debugPrint(
        'ConnectAI: Đã yêu cầu đăng ký FCM.',
      );
    } catch (e) {
      debugPrint('Không thể đăng ký FCM: $e');
    }

    debugPrint(
      'ConnectAI Notification Service đã khởi tạo.',
    );
  }

  // LƯU FIREBASE INSTALLATION ID VÀO FIRESTORE.
  Future<void> saveInstallationIdForUser(String uid) async {
    final installationId = _latestInstallationId;

    if (installationId == null || installationId.isEmpty) {
      debugPrint(
        'ConnectAI: Chưa có Firebase Installation ID.',
      );
      return;
    }

    await _saveInstallationId(uid, installationId);
  }

  Future<void> _saveInstallationId(
      String uid,
      String installationId,
      ) async {
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .set(
        {
          'fcmInstallationIds':
          FieldValue.arrayUnion([installationId]),
        },
        SetOptions(merge: true),
      );

      debugPrint(
        'ConnectAI: Đã lưu Installation ID cho $uid',
      );
    } catch (e) {
      debugPrint(
        'Lỗi lưu Firebase Installation ID: $e',
      );
    }
  }

  // HIỂN THỊ THÔNG BÁO KHI ỨNG DỤNG ĐANG MỞ.
  Future<void> _showForegroundNotification(
      RemoteMessage message,
      ) async {
    final title = message.notification?.title ??
        message.data['title']?.toString() ??
        'ConnectAI';

    final body = message.notification?.body ??
        message.data['body']?.toString() ??
        'Bạn có thông báo mới.';

    await _localNotifications.show(
      message.hashCode,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.max,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
          playSound: true,
        ),
      ),
      payload: message.data['postId']?.toString(),
    );
  }

  // MỞ MÀN HÌNH THÔNG BÁO.
  void _openNotificationScreen() {
    final navigator = connectAINavigatorKey.currentState;

    if (navigator == null) {
      debugPrint(
        'ConnectAI: Navigator chưa sẵn sàng.',
      );
      return;
    }

    navigator.push(
      MaterialPageRoute(
        builder: (_) => const NotificationScreen(),
      ),
    );
  }

  // XỬ LÝ KHI MỞ ỨNG DỤNG TỪ THÔNG BÁO.
  Future<void> handleInitialMessage() async {
    final message = await _messaging.getInitialMessage();

    if (message != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openNotificationScreen();
      });
    }
  }
}
