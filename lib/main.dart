import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'data/services/notification_service.dart';
import 'features/dashboard/admin_dashboard.dart';
import 'features/dashboard/teacher_dashboard.dart';
import 'data/repositories/profile_repository.dart';
import 'features/auth/forgot_password_screen.dart';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'core/constants/app_constants.dart';
import 'data/services/auth_service.dart';
import 'data/repositories/attendance_repository.dart';
import 'features/auth/login_page.dart';

/// Feature 22: Advanced Resilient HTTP Client with Socket-level control
class ResilientHttpClient extends http.BaseClient {
  late final IOClient _inner;
  final Duration timeout = const Duration(seconds: 90);

  ResilientHttpClient() {
    final HttpClient client = HttpClient()
      ..connectionTimeout = timeout
      ..idleTimeout = timeout;
    _inner = IOClient(client);
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _inner.send(request).timeout(timeout, onTimeout: () {
      throw http.ClientException(
        'Connection timed out after ${timeout.inSeconds}s (Decisive F22 resilience)',
        request.url,
      );
    });
  }

  @override
  void close() {
    _inner.close();
    super.close();
  }
}

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    
    await dotenv.load(fileName: ".env");
    
    // Feature 21: Inject custom client with 60s timeout
    await Supabase.initialize(
      url: dotenv.env['SUPABASE_URL'] ?? '',
      anonKey: dotenv.env['SUPABASE_ANON_KEY'] ?? '',
      httpClient: ResilientHttpClient(),
    );

    await NotificationService().initialize();

    runApp(
      const ProviderScope(
        child: MyApp(),
      ),
    );
  }, (error, stackTrace) {
    debugPrint('GLOBAL ERROR CAUGHT (F21 Resilience): $error');
    // Prevent the app from crashing. Log it and allow the app to stay alive.
    if (error.toString().contains('121') || error.toString().contains('semaphore')) {
      debugPrint('Detected Semaphore Timeout (O121) - Silencing to allow internal retry.');
    }
  });
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.schoolName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFF9A825),
          primary: const Color(0xFFF9A825),
          secondary: const Color(0xFF3E2723),
          surface: const Color(0xFF160D0B),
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
            side: BorderSide(color: const Color(0xFFF9A825).withOpacity(0.1)),
          ),
          color: const Color(0xFF1A0F0E),
        ),
      ),
      themeMode: ThemeMode.dark,
      home: const AuthWrapper(),
    );
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  String? _role;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checkAuth();
    Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      if (mounted) _checkAuth();
    });
  }

  Future<void> _checkAuth() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    
    try {
      // Process nightly absents rule
      try {
        await AttendanceRepository().autoProcessNightlyAbsents();
      } catch (_) {}

      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        if (mounted) setState(() => _loading = false);
        return;
      }

      final profile = await ProfileRepository().getProfile(session.user.id);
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
          // Feature 21: Detect Semaphore Timeout or Auth failure
          if (e.toString().contains('121') || e.toString().contains('semaphore') || e.toString().contains('AuthRetryable')) {
            _error = "Network interference detected. Please ensure your internet is stable.";
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: const Color(0xFF0F0A09),
        body: Stack(
          children: [
            // Background Auras
            Positioned(
              top: -100,
              left: -100,
              child: Container(
                width: 300,
                height: 300,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFF9A825).withValues(alpha: 0.15),
                ),
              ),
            ),
            Positioned(
              bottom: -150,
              right: -150,
              child: Container(
                width: 400,
                height: 400,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF3E2723).withValues(alpha: 0.2),
                ),
              ),
            ),
            Center(
              child: TweenAnimationBuilder(
                tween: Tween<double>(begin: 0.8, end: 1.2),
                duration: const Duration(seconds: 3),
                curve: Curves.easeInOut,
                builder: (context, double scale, child) {
                  return Container(
                    width: 400 * scale,
                    height: 400 * scale,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          const Color(0xFFF9A825).withValues(alpha: 0.1),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TweenAnimationBuilder(
                    tween: Tween<double>(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 1500),
                    curve: Curves.elasticOut,
                    builder: (context, double value, child) {
                      return Transform.scale(
                        scale: value,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFF9A825).withValues(alpha: 0.4 * value),
                                blurRadius: 40 * value,
                                spreadRadius: 10 * value,
                              )
                            ],
                          ),
                          child: Image.asset(
                            'assets/logo.png',
                            height: 120,
                            errorBuilder: (context, error, stackTrace) => const Icon(
                              Icons.school,
                              color: Color(0xFFF9A825),
                              size: 80,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 50),
                  Text(
                    'SHIKSHA NIKETAN',
                    style: GoogleFonts.outfit(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 8,
                      shadows: [
                        Shadow(
                          color: const Color(0xFFF9A825).withValues(alpha: 0.5),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Building Foundations for a Brighter Future',
                    style: GoogleFonts.outfit(
                      color: Colors.white24,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(height: 40),
                  if (_error != null) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 40),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.outfit(color: Colors.redAccent, fontSize: 13),
                      ),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      onPressed: _checkAuth,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Attempt Reconnect'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFF9A825),
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: () async {
                        setState(() => _loading = true);
                        await AuthService().systemReset();
                        if (mounted) _checkAuth();
                      },
                      icon: const Icon(Icons.restart_alt_rounded, size: 16, color: Colors.white54),
                      label: const Text('Clear Cache & Reset System', style: TextStyle(color: Colors.white54, fontSize: 11)),
                    ),
                  ] else
                    const SizedBox(
                      width: 140,
                      child: LinearProgressIndicator(
                        backgroundColor: Colors.white10,
                        color: Color(0xFFF9A825),
                        minHeight: 2,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) return const LoginPage();

    if (_role == 'admin') return const AdminDashboard();
    return const TeacherDashboard();
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = AuthService();
  bool _loading = false;
  bool _canUseBiometrics = false;

  @override
  void initState() {
    super.initState();
    _checkBiometrics();
  }

  Future<void> _checkBiometrics() async {
    final canUse = await _authService.canUseBiometrics();
    final isEnabled = await _authService.isBiometricEnabled();
    if (mounted) {
      setState(() {
        _canUseBiometrics = canUse && isEnabled;
      });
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
        // Offer to enable biometrics if supported
        final canUse = await _authService.canUseBiometrics();
        if (canUse) {
          await _authService.saveCredentials(
            _emailController.text.trim(),
            _passwordController.text.trim(),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: ${e.toString()}')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleBiometricLogin() async {
    setState(() => _loading = true);
    final success = await _authService.authenticateWithBiometrics();
    if (!success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Biometric authentication failed')),
      );
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final secondaryColor = Theme.of(context).colorScheme.secondary;

    return Scaffold(
      backgroundColor: const Color(0xFF0F0A09),
      body: Stack(
        children: [
          // Background Glow Auras
          Positioned(
            top: -150,
            right: -100,
            child: Container(
              width: 400,
              height: 400,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: secondaryColor.withOpacity(0.15),
              ),
            ),
          ),
          Positioned(
            bottom: -150,
            left: -100,
            child: Container(
              width: 500,
              height: 500,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: primaryColor.withOpacity(0.08),
              ),
            ),
          ),
          // Content
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Logo & Header
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: primaryColor.withOpacity(0.3),
                          blurRadius: 30,
                          spreadRadius: 2,
                        )
                      ],
                    ),
                    child: Image.asset(
                      'assets/logo.png',
                      height: 100,
                      errorBuilder: (_, __, ___) => Icon(Icons.school, size: 80, color: primaryColor),
                    ),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'SHIKSHA NIKETAN',
                    style: GoogleFonts.outfit(
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: 4,
                      shadows: [
                        Shadow(color: primaryColor.withOpacity(0.5), blurRadius: 15),
                      ],
                    ),
                  ),
                  Text(
                    'FACULTY ACCESS PORTAL',
                    style: GoogleFonts.outfit(
                      fontSize: 12,
                      color: Colors.white38,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 48),
                  // Login Card
                  Container(
                    width: 450,
                    padding: const EdgeInsets.all(40),
                    decoration: BoxDecoration(
                      color: const Color(0xFF160D0B),
                      borderRadius: BorderRadius.circular(32),
                      border: Border.all(color: primaryColor.withOpacity(0.1)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.5),
                          blurRadius: 40,
                          offset: const Offset(0, 20),
                        ),
                        BoxShadow(
                          color: primaryColor.withOpacity(0.03),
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
                            labelStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
                            prefixIcon: Icon(Icons.alternate_email_rounded, color: primaryColor.withOpacity(0.7)),
                            filled: true,
                            fillColor: Colors.black.withOpacity(0.2),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(color: Colors.white.withOpacity(0.05)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(color: primaryColor.withOpacity(0.5), width: 2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: true,
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            labelText: 'Security Key',
                            labelStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
                            prefixIcon: Icon(Icons.key_rounded, color: primaryColor.withOpacity(0.7)),
                            filled: true,
                            fillColor: Colors.black.withOpacity(0.2),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(color: Colors.white.withOpacity(0.05)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(color: primaryColor.withOpacity(0.5), width: 2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () {
                              Navigator.push(context, MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()));
                            },
                            child: Text(
                              'Forgot Security Key?',
                              style: GoogleFonts.outfit(color: primaryColor.withOpacity(0.7), fontSize: 13, fontWeight: FontWeight.bold),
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
                                  onPressed: _loading ? null : _signIn,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: primaryColor,
                                    foregroundColor: Colors.black,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    elevation: 8,
                                    shadowColor: primaryColor.withOpacity(0.4),
                                  ),
                                  child: _loading
                                      ? const SizedBox(
                                          height: 24,
                                          width: 24,
                                          child: CircularProgressIndicator(color: Colors.black, strokeWidth: 3),
                                        )
                                      : Text(
                                          'ACCESS PORTAL',
                                          style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 1.5),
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
                                  color: Colors.white.withOpacity(0.05),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: primaryColor.withOpacity(0.1)),
                                ),
                                child: IconButton(
                                  onPressed: _loading ? null : _handleBiometricLogin,
                                  icon: Icon(Icons.fingerprint_rounded, color: primaryColor, size: 32),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 48),
                  Text(
                    '© 2026 SHIKSHA NIKETAN • SECURE ENVIRONMENT',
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
        ],
      ),
    );
  }
}
