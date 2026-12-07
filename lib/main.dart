
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';

import 'firebase_options.dart';
import 'screens/auth_gate.dart';
import 'theme/connectai_theme.dart';
import 'services/connectai_notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Hiển thị giao diện ngay, không chờ Firebase khởi tạo.
  runApp(const ConnectAIApp());
}

class ConnectAIApp extends StatelessWidget {
  const ConnectAIApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ConnectAIThemeController.mode,
      builder: (context, currentMode, child) {
        return MaterialApp(
          title: 'ConnectAI',
          debugShowCheckedModeBanner: false,

          navigatorKey: connectAINavigatorKey,

          theme: ConnectAITheme.light,
          darkTheme: ConnectAITheme.dark,
          themeMode: currentMode,

          home: const AppStartupScreen(),
        );
      },
    );
  }
}

// ==========================================
// SPLASH SCREEN + KHỞI TẠO FIREBASE
// ==========================================

class AppStartupScreen extends StatefulWidget {
  const AppStartupScreen({super.key});

  @override
  State<AppStartupScreen> createState() =>
      _AppStartupScreenState();
}

class _AppStartupScreenState extends State<AppStartupScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animationController;

  late final Animation<double> _scaleAnimation;
  late final Animation<double> _rotationAnimation;
  late final Animation<double> _fadeAnimation;

  bool _isReady = false;
  bool _isInitializing = false;

  String? _errorMessage;

  bool _appCheckInitialized = false;
  bool _notificationInitialized = false;

  @override
  void initState() {
    super.initState();

    // Animation logo.
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    _scaleAnimation = Tween<double>(
      begin: 0.82,
      end: 1.08,
    ).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: Curves.easeInOut,
      ),
    );

    _rotationAnimation = Tween<double>(
      begin: -0.04,
      end: 0.04,
    ).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: Curves.easeInOut,
      ),
    );

    _fadeAnimation = Tween<double>(
      begin: 0,
      end: 1,
    ).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(
          0.15,
          0.75,
          curve: Curves.easeIn,
        ),
      ),
    );

    _animationController.repeat(reverse: true);

    // Bắt đầu khởi tạo hệ thống.
    _initializeApp();
  }

  // ==========================================
  // KHỞI TẠO FIREBASE
  // ==========================================

  Future<void> _initializeApp() async {
    if (_isInitializing || _isReady) return;

    setState(() {
      _isInitializing = true;
      _errorMessage = null;
    });

    try {
      // 1. Khởi tạo Firebase.
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }

      // 2. Khởi tạo Firebase App Check.
      if (!_appCheckInitialized) {
        await FirebaseAppCheck.instance.activate(
          providerAndroid: kDebugMode
              ? const AndroidDebugProvider()
              : const AndroidPlayIntegrityProvider(),
        );

        _appCheckInitialized = true;
      }

      // 3. Khởi tạo hệ thống thông báo.
      if (!_notificationInitialized) {
        await ConnectAINotificationService.instance.initialize();

        _notificationInitialized = true;
      }

      if (!mounted) return;

      setState(() {
        _isReady = true;
        _isInitializing = false;
      });

      // Xử lý trường hợp mở ứng dụng từ thông báo.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ConnectAINotificationService.instance
              .handleInitialMessage();
        }
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isInitializing = false;
        _errorMessage = e.toString();
      });
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Firebase đã sẵn sàng: chuyển sang AuthGate.
    if (_isReady) {
      return const AuthGate();
    }

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF17102F),
              Color(0xFF30206B),
              Color(0xFF6558F5),
              Color(0xFF21164B),
            ],
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Ánh sáng trang trí phía trên.
            Positioned(
              top: -100,
              right: -80,
              child: _glowCircle(260),
            ),

            // Ánh sáng trang trí phía dưới.
            Positioned(
              bottom: -120,
              left: -100,
              child: _glowCircle(300),
            ),

            // Nội dung Splash Screen.
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Spacer(),

                  // Logo animation.
                  AnimatedBuilder(
                    animation: _animationController,
                    builder: (context, child) {
                      return Transform.rotate(
                        angle: _rotationAnimation.value,
                        child: Transform.scale(
                          scale: _scaleAnimation.value,
                          child: child,
                        ),
                      );
                    },
                    child: Container(
                      width: 125,
                      height: 125,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xFF9B8FFF),
                            Color(0xFF6558F5),
                            Color(0xFF4333C7),
                          ],
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.5),
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF9B8FFF)
                                .withValues(alpha: 0.45),
                            blurRadius: 40,
                            spreadRadius: 8,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.hub_rounded,
                        color: Colors.white,
                        size: 70,
                      ),
                    ),
                  ),

                  const SizedBox(height: 35),

                  // Tên ứng dụng.
                  FadeTransition(
                    opacity: _fadeAnimation,
                    child: const Text(
                      'CONNECTAI',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 5,
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  FadeTransition(
                    opacity: _fadeAnimation,
                    child: Text(
                      'Kết nối không giới hạn',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.75),
                        fontSize: 14,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),

                  const Spacer(),

                  // Trạng thái tải hoặc thông báo lỗi.
                  if (_errorMessage == null) ...[
                    const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Đang khởi tạo ConnectAI...',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.75),
                        fontSize: 12,
                      ),
                    ),
                  ] else ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 30,
                      ),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.wifi_off_rounded,
                            color: Colors.white,
                            size: 30,
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Không thể khởi tạo ứng dụng',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _errorMessage!,
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.7),
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: _isInitializing
                                ? null
                                : _initializeApp,
                            child: const Text('Thử lại'),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 45),

                  Text(
                    'CONNECTAI © 2026',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.45),
                      fontSize: 10,
                      letterSpacing: 2,
                    ),
                  ),

                  const SizedBox(height: 25),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Vòng sáng trang trí.
  Widget _glowCircle(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            const Color(0xFF9B8FFF).withValues(alpha: 0.22),
            const Color(0xFF6558F5).withValues(alpha: 0.05),
            Colors.transparent,
          ],
        ),
      ),
    );
  }
}
