import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:app_links/app_links.dart';
import 'data/services/notification_service.dart';
import 'features/calendar/calendar_screen.dart';
import 'data/repositories/profile_repository.dart';
import 'data/services/auth_service.dart';
import 'data/services/access_control_service.dart';
import 'widgets/app_shell/app_shell.dart';
import 'core/navigation/app_navigation_provider.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'core/constants/app_constants.dart';
import 'core/utils/responsive_util.dart';
import 'features/auth/splash_screen.dart';
import 'data/repositories/attendance_repository.dart';
import 'widgets/shared/responsive_viewport_frame.dart';



// Feature 22 removed - Using default client for better Windows compatibility
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    
    bool envLoaded = false;
    try {
      await dotenv.load(fileName: ".env");
      envLoaded = true;
      debugPrint('F21: .env loaded from root');
    } catch (_) {
      try {
        await dotenv.load(fileName: "assets/.env");
        envLoaded = true;
        debugPrint('F21: .env loaded from assets');
      } catch (e) {
        debugPrint('F21 Error: All .env load attempts failed: $e');
      }
    }
    
    final supabaseUrl = dotenv.env['SUPABASE_URL'];
    final supabaseAnonKey = dotenv.env['SUPABASE_ANON_KEY'];

    if (envLoaded && supabaseUrl != null && supabaseAnonKey != null) {
      try {
        await Supabase.initialize(
          url: supabaseUrl,
          anonKey: supabaseAnonKey,
          realtimeClientOptions: const RealtimeClientOptions(
            eventsPerSecond: 2,
          ),
        );
        debugPrint('F21: Supabase initialized');
      } catch (e) {
        debugPrint('F21 Error: Supabase init failed: $e');
      }
    } else {
      debugPrint('F21 Critical: Cannot initialize Supabase - Environment variables missing.');
    }

    try {
      await AccessControlService().initializePermissions();
      await NotificationService().initialize(navigatorKey);
      debugPrint('F21: Services initialized');
    } catch (e) {
      debugPrint('F21 Error: Service init failed: $e');
    }

    runApp(
      const ProviderScope(
        child: MyApp(),
      ),
    );
  }, (error, stackTrace) {
    final errorStr = error.toString();
    
    // Feature 25: Realtime resilience - suppress noisy 1006 disconnect logs 
    // as they are handled by the automatic re-subscription layer.
    if (errorStr.contains('1006') || errorStr.contains('Abnormal Closure')) {
      debugPrint('F25 Resilience: Transient Realtime disconnect (1006) was handled silently.');
      return;
    }

    debugPrint('GLOBAL ERROR CAUGHT (F21 Resilience): $error');
    // Prevent the app from crashing. Log it and allow the app to stay alive.
    if (errorStr.contains('121') || errorStr.contains('semaphore')) {
      debugPrint('Detected Semaphore Timeout (O121) - Silencing to allow internal retry.');
    }
  });
}

class _AppScrollBehavior extends MaterialScrollBehavior {
  const _AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
    PointerDeviceKind.touch,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.unknown,
  };
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  /// Allows any descendant to toggle theme via MyApp.of(context).toggleTheme()
  static State<MyApp> of(BuildContext context) =>
      context.findAncestorStateOfType<_MyAppState>()!;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  ThemeMode themeMode = ThemeMode.dark; 

  @override
  void initState() {
    super.initState();
  }

  bool get isDarkMode => themeMode == ThemeMode.dark;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.schoolName,
      debugShowCheckedModeBanner: false,
      scrollBehavior: const _AppScrollBehavior(),
      // Dark Theme
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFF9A825),
          primary: const Color(0xFFF9A825),
          secondary: const Color(0xFF3E2723),
          surface: const Color(0xFF160D0B),
          onSurface: Colors.white,
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF0F0A09),
        textTheme: GoogleFonts.outfitTextTheme(ThemeData.dark().textTheme),
        appBarTheme: AppBarTheme(
          backgroundColor: const Color(0xFF160D0B),
          foregroundColor: const Color(0xFFF9A825),
          centerTitle: true,
          titleTextStyle: GoogleFonts.outfit(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: const Color(0xFFF9A825),
          ),
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: const Color(0xFFF9A825).withValues(alpha: 0.1)),
          ),
          color: const Color(0xFF1A0F0E),
        ),
      ),
      themeMode: ThemeMode.dark,
      navigatorKey: navigatorKey,
      routes: {
        '/calendar': (context) => CalendarScreen(),
      },
      home: const AuthWrapper(),
    );
  }
}

class AuthWrapper extends ConsumerStatefulWidget {
  const AuthWrapper({super.key});

  @override
  ConsumerState<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends ConsumerState<AuthWrapper> {
  String? _role;
  bool _loading = true;
  String? _error;
  late AppLinks _appLinks;
  StreamSubscription? _linkSubscription;
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _initDeepLinks();
    _startSplashTimer();
    _checkAuth();
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
      if (mounted) {
        if (data.event == AuthChangeEvent.tokenRefreshed || data.event == AuthChangeEvent.signedIn) {
          // Force clear manual logout flag on any successful auth activity
          await AuthService().clearManualLogoutFlag();
          unawaited(_checkAuth());
        } else if (data.event == AuthChangeEvent.signedOut) {
          // Proactive Recovery: Only try re-login if it WASNT a manual logout
          // (refreshSessionOrLogin internally checks the manual_logout flag now)
          await AuthService().refreshSessionOrLogin();
          unawaited(_checkAuth());
        }
      }
    });
  }

  bool _timerFinished = false;

  void _startSplashTimer() {
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() => _timerFinished = true);
      }
    });
  }

  @override
  void dispose() {
    _linkSubscription?.cancel();
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _initDeepLinks() async {
    _appLinks = AppLinks();

    // Handle links when app is in foreground or background
    _linkSubscription = _appLinks.uriLinkStream.listen((uri) {
      _handleDeepLink(uri);
    });

    // Handle link that opened the app
    final appLink = await _appLinks.getInitialLink();
    if (appLink != null) {
      _handleDeepLink(appLink);
    }
  }

  void _handleDeepLink(Uri uri) {
    debugPrint('Deep Link received: $uri');
    if (uri.scheme == 'shikshaniketan' && uri.host == 'salary' && uri.path == '/preview') {
      // Check if user is logged in before navigating
      if (Supabase.instance.client.auth.currentSession != null) {
        ref.read(appNavigationProvider.notifier).navigateTo(ViewId.salaryPreview);
      }
    }
  }

  Future<void> _checkAuth() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    
    try {
      var session = Supabase.instance.client.auth.currentSession;

      // ── Silent Recovery ──────────────────────────────────────────────────────
      // If no live session (expired JWT or fresh app launch after token rotation),
      // attempt soft-refresh then hard re-login using securely stored credentials.
      // Only skipped when the user explicitly tapped "Logout" (manual_logout flag).
      if (session == null || session.isExpired) {
        debugPrint('AuthWrapper: No active session. Attempting silent recovery...');
        final recovered = await AuthService().refreshSessionOrLogin();
        if (!recovered) {
          // Truly logged out or no stored credentials — show login page
          if (mounted) setState(() => _loading = false);
          return;
        }
        session = Supabase.instance.client.auth.currentSession;
        if (session == null) {
          if (mounted) setState(() => _loading = false);
          return;
        }
        debugPrint('AuthWrapper: Silent recovery succeeded. Initializing permissions...');
        await AccessControlService().initializePermissions();
      }
      // ─────────────────────────────────────────────────────────────────────────

      final profile = await ProfileRepository().getProfile(session.user.id);
      AccessControlService().primeCurrentUserRole(profile.role, session.user.id);
      
      // Feature: Process nightly absents only for admins to avoid RLS spam
      if (profile.role == 'admin') {
        try {
          await AttendanceRepository().autoProcessNightlyAbsents();
        } catch (_) {}
      }

      if (mounted) {
        setState(() {
          _role = profile.role;
          _loading = false;
        });

      }
    } catch (e) {
      debugPrint('AuthWrapper Error: $e');
      if (mounted) {
        setState(() {
          _loading = false;
          final errorStr = e.toString();
          if (errorStr.contains('NotInitializedError') || errorStr.contains('initialize')) {
            _error = "System failed to initialize correctly. Please ensure the school configuration (.env) is present and valid.";
          } else if (errorStr.contains('121') || errorStr.contains('semaphore') || errorStr.contains('AuthRetryable') || 
                     errorStr.contains('ClientException') || errorStr.contains('Connection closed')) {
            _error = "Connection to school servers was interrupted. Tap below to try again.";
          } else {
            _error = "Unexpected authentication error. Please try again later.";
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || !_timerFinished || _error != null) {
      return Enterprise3DSplashUI(
        error: _error,
        onRetry: _checkAuth,
      );
    }
    
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) return const LoginPage();

    if (_role != null) return AppShell(role: _role!);
    return const LoginPage();
  }
}


class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = AuthService();
  bool _loading = false;
  bool _canUseBiometrics = false;
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _checkBiometrics();
  }

  Future<void> _checkBiometrics() async {
    final canUse = await _authService.canUseBiometrics();
    final isEnabled = await _authService.isBiometricEnabled();
    final savedEmail = await _authService.getSavedEmail();

    if (mounted) {
      if (savedEmail != null) {
        _emailController.text = savedEmail;
      }
      
      setState(() {
        _canUseBiometrics = canUse && isEnabled;
      });

      // Auto-trigger if enabled and credentials exist
      if (_canUseBiometrics && savedEmail != null) {
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted) _handleBiometricLogin();
        });
      }
    }
  }

  Future<void> _signIn() async {
    setState(() => _loading = true);
    try {
      final response = await Supabase.instance.client.auth.signInWithPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );
      
      if (response.session != null) {
        // ALWAYS save credentials for 24/7 Resilience layer (Encrypted in SecureStorage)
        await _authService.saveCredentials(
          _emailController.text.trim(),
          _passwordController.text.trim(),
        );
        await _authService.recordPasswordLoginEvent();
        await AccessControlService().initializePermissions();
        AccessControlService().primeCurrentUserRole(null, response.session!.user.id);
        
        // Clear manual logout flag since we just logged in successfully
        await _authService.clearManualLogoutFlag();

        final canUse = await _authService.canUseBiometrics();
        if (canUse && mounted) {
          setState(() {
            _canUseBiometrics = true;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        final errorStr = e.toString();
        String message = 'Error: $errorStr';
        
        if (errorStr.contains('121') || errorStr.contains('semaphore') || errorStr.contains('Timeout')) {
          message = 'Connection timed out. Please check your signal and try again.';
        } else if (errorStr.contains('Invalid login')) {
          message = 'Invalid credentials. Please check your email and security key.';
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: errorStr.contains('institution') || errorStr.contains('leave_active') ? Colors.redAccent : null,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleBiometricLogin() async {
    setState(() => _loading = true);
    try {
      final result = await _authService.authenticateWithBiometricsDetailed();
      if (!result.success && mounted) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                result.message ?? 'Biometric authentication failed or cancelled.',
              ),
              duration: const Duration(seconds: 5),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        final errorStr = e.toString();
        String message = 'Biometric login error: $errorStr';
        if (errorStr.contains('No credentials saved')) {
          message = 'No saved credentials for biometric login. Please log in manually first.';
        } else if (errorStr.contains('Not available')) {
          message = 'Biometric authentication is not available on this device or not set up.';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final secondaryColor = Theme.of(context).colorScheme.secondary;
    final size = MediaQuery.sizeOf(context);
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final horizontalPadding = ResponsiveUtil.pageHorizontalPadding(context);
    final topAuraSize = ResponsiveUtil.clampDouble(size.width * 0.35, 260, 400);
    final bottomAuraSize = ResponsiveUtil.clampDouble(size.width * 0.44, 320, 500);
    final logoSize = ResponsiveUtil.clampDouble(size.width * 0.18, 140, 180);
    final titleFontSize = ResponsiveUtil.clampDouble(size.width * 0.036, 24, 32);
    final subtitleFontSize = ResponsiveUtil.clampDouble(size.width * 0.013, 10, 12);
    final cardWidth = ResponsiveUtil.cardWidth(
      size.width,
      horizontalPadding: horizontalPadding,
      minWidth: 300,
      maxWidth: 450,
    );
    final cardPadding = EdgeInsets.all(
      ResponsiveUtil.adaptiveValue(
        size.width,
        mobile: 24,
        tablet: 32,
        desktop: 40,
      ),
    );

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
            const Color(0xFF2A120D),
            const Color(0xFF160D0B),
            const Color(0xFF0F0A09),
          ],
          ),
        ),
        child: Stack(
          children: [
          // Background Glow Auras
          Positioned(
            top: -150,
            right: -100,
            child: Container(
              width: topAuraSize,
              height: topAuraSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: secondaryColor.withValues(alpha: 0.15),
              ),
            ),
          ),
          Positioned(
            bottom: -150,
            left: -100,
            child: Container(
              width: bottomAuraSize,
              height: bottomAuraSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: primaryColor.withValues(alpha: 0.08),
              ),
            ),
          ),
          // Content
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  24,
                  horizontalPadding,
                  24 + keyboardInset,
                ),
                child: ResponsiveViewportFrame(
                  maxWidth: 560,
                  child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                    // Logo & Header
	                    SizedBox(
	                      width: logoSize,
	                      height: logoSize,
	                      child: Center(
	                        child: Image.asset(
	                          'assets/logo1.jpg',
	                          height: logoSize,
	                          errorBuilder: (_, __, ___) => Icon(
	                            Icons.school,
	                            size: ResponsiveUtil.clampDouble(
	                              logoSize * 0.67,
	                              96,
	                              120,
	                            ),
	                            color: primaryColor,
	                          ),
	                        ),
	                      ),
	                    ),
	                  const SizedBox(height: 32),
	                  SizedBox(
	                    width: double.infinity,
	                    child: FittedBox(
	                      fit: BoxFit.scaleDown,
	                      child: Text(
	                        'SHIKSHA NIKETAN',
	                        style: GoogleFonts.outfit(
	                          fontSize: titleFontSize,
	                          fontWeight: FontWeight.w900,
	                          color: Colors.white,
	                          letterSpacing: 4,
	                          shadows: [
	                            Shadow(
	                              color: primaryColor.withValues(alpha: 0.5),
	                              blurRadius: 15,
	                            ),
	                          ],
	                        ),
	                      ),
	                    ),
	                  ),
	                  SizedBox(
	                    width: double.infinity,
	                    child: FittedBox(
	                      fit: BoxFit.scaleDown,
	                      child: Text(
	                        'FACULTY ACCESS PORTAL',
	                        style: GoogleFonts.outfit(
	                          fontSize: subtitleFontSize,
	                          color: Colors.white38,
	                          fontWeight: FontWeight.bold,
	                          letterSpacing: 2,
	                        ),
	                      ),
	                    ),
	                  ),
                  const SizedBox(height: 48),
                  // Login Card
	                  ConstrainedBox(
	                    constraints: BoxConstraints(maxWidth: cardWidth),
	                    child: Container(
	                      width: double.infinity,
	                      padding: cardPadding,
	                      decoration: BoxDecoration(
	                        color: const Color(0xFF160D0B),
	                        borderRadius: BorderRadius.circular(24),
	                        border: Border.all(color: primaryColor.withValues(alpha: 0.1)),
	                        boxShadow: [
	                          BoxShadow(
	                            color: Colors.black.withValues(alpha: 0.3),
	                            blurRadius: 40,
	                            offset: const Offset(0, 20),
	                          ),
	                          BoxShadow(
	                            color: primaryColor.withValues(alpha: 0.03),
	                            blurRadius: 20,
	                          ),
	                        ],
	                      ),
	                      child: Column(
	                      crossAxisAlignment: CrossAxisAlignment.start,
	                      children: [
                         Text(
                           'Authentication',
                           style: GoogleFonts.outfit(
                             fontSize: 22,
                             fontWeight: FontWeight.bold,
                             color: primaryColor,
                           ),
                         ),
                         const SizedBox(height: 8),
                          Text(
                            'Provide your institutional credentials',
                            style: GoogleFonts.outfit(
                              fontSize: 14,
                              color: Colors.white38,
                            ),
                          ),
                        const SizedBox(height: 40),
                          TextFormField(
                            controller: _emailController,
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                               labelText: 'Authorized Email',
                               labelStyle: TextStyle(color: Colors.white.withValues(alpha: 0.5)),
                               prefixIcon: Icon(Icons.alternate_email_rounded, color: primaryColor.withValues(alpha: 0.7)),
                               filled: true,
                               fillColor: Colors.black.withValues(alpha: 0.2),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(20),
                              borderSide: BorderSide.none,
                            ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(20),
                                 borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
                               ),
                             focusedBorder: OutlineInputBorder(
                               borderRadius: BorderRadius.circular(20),
                               borderSide: BorderSide(color: primaryColor.withValues(alpha: 0.5), width: 2),
                             ),
                           ),
                         ),
                        const SizedBox(height: 24),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              style: const TextStyle(color: Colors.white),
                              decoration: InputDecoration(
                                labelText: 'Security Key',
                                labelStyle: TextStyle(color: Colors.white.withValues(alpha: 0.5)),
                                prefixIcon: Icon(Icons.key_rounded, color: primaryColor.withValues(alpha: 0.7)),
                               suffixIcon: IconButton(
                                 icon: Icon(
                                   _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                                   color: Colors.white24,
                                   size: 18,
                                 ),
                                 onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                               ),
                               filled: true,
                               fillColor: Colors.black.withValues(alpha: 0.2),
                               border: OutlineInputBorder(
                                 borderRadius: BorderRadius.circular(20),
                                 borderSide: BorderSide.none,
                               ),
                               enabledBorder: OutlineInputBorder(
                                 borderRadius: BorderRadius.circular(20),
                                 borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
                               ),
                               focusedBorder: OutlineInputBorder(
                                 borderRadius: BorderRadius.circular(20),
                                 borderSide: BorderSide(color: primaryColor.withValues(alpha: 0.5), width: 2),
                               ),
                             ),
                           ),
                         const SizedBox(height: 12),
                         Align(
                           alignment: Alignment.centerRight,
                           child: TextButton(
                             onPressed: () {
                               ref.read(appNavigationProvider.notifier).navigateTo(ViewId.forgotPassword);
                             },
                             child: Text(
                               'Forgot Security Key?',
                               style: GoogleFonts.outfit(color: primaryColor.withValues(alpha: 0.7), fontSize: 13, fontWeight: FontWeight.bold),
                             ),
                           ),
                         ),
                        const SizedBox(height: 28),
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: SizedBox(
                                height: 60,
                                child: ElevatedButton(
                                  onPressed: _loading 
                                    ? null 
                                    : _signIn,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: primaryColor,
                                    foregroundColor: Colors.black,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    elevation: 8,
                                    shadowColor: primaryColor.withValues(alpha: 0.4),
                                  ),
                                  child: _loading
                                      ? const SizedBox(
                                          height: 24,
                                          width: 24,
                                          child: CircularProgressIndicator(color: Colors.black, strokeWidth: 3),
                                        )
	                                      : FittedBox(
	                                          fit: BoxFit.scaleDown,
	                                          child: Text(
	                                            'ACCESS PORTAL',
	                                            style: GoogleFonts.outfit(
	                                              fontSize: 16,
	                                              fontWeight: FontWeight.w900,
	                                              letterSpacing: 1.5,
	                                            ),
	                                          ),
	                                        ),
                                ),
                              ),
                            ),
                            if (_canUseBiometrics) ...[
                              const SizedBox(width: 16),
                              Container(
                                height: 60,
                                width: 60,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: primaryColor.withValues(alpha: 0.1)),
                                ),
                                child: IconButton(
                                  onPressed: _loading ? null : _handleBiometricLogin,
                                  icon: Icon(Icons.fingerprint_rounded, color: primaryColor, size: 32),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 16),
                        Center(
                          child: TextButton.icon(
                            onPressed: () async {
                              setState(() => _loading = true);
                              await _authService.systemReset();
                              if (!context.mounted) return;
                              setState(() => _loading = false);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('App cache cleared. System reset complete.')),
                              );
                            },
                            icon: const Icon(Icons.restart_alt_rounded, size: 16, color: Colors.white24),
                            label: const Text('Clear App Cache & Reset', style: TextStyle(color: Colors.white24, fontSize: 11)),
                          ),
                        ),
	                      ],
	                    ),
	                  ),
	                  ),
                  const SizedBox(height: 48),
	                  Text(
	                    '© 2026 SHIKSHA NIKETAN • SECURE ENVIRONMENT',
	                    textAlign: TextAlign.center,
	                    style: GoogleFonts.outfit(
                      fontSize: 10,
                      color: Colors.white12,
                      letterSpacing: 1,
                    ),
                  ),
	                ],
	              ),
	            ),
	          ),
	        ),
	      ),
	        ],
	      ),
	    ),
    );
  }
}
