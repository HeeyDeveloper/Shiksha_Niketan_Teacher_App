import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shiksha_niketan/core/utils/stream_resilience.dart';

class AuthService {
  final LocalAuthentication _auth = LocalAuthentication();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final _supabase = Supabase.instance.client;
  static bool _isRefreshing = false;

  Future<void> _recordLoginEvent({
    required String authMethod,
    String? deviceLabelOverride,
    String? platformOverride,
  }) async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    String platform = platformOverride ?? defaultTargetPlatform.toString().split('.').last;
    String deviceLabel = deviceLabelOverride ?? 'Web/Desktop Browser';
    
    // Simple detection based on platform
    if (platformOverride == null) {
      if (kIsWeb) {
        platform = 'web';
      } else {
        switch (defaultTargetPlatform) {
          case TargetPlatform.android: platform = 'android'; break;
          case TargetPlatform.iOS: platform = 'ios'; break;
          case TargetPlatform.windows: platform = 'windows'; break;
          case TargetPlatform.linux: platform = 'linux'; break;
          case TargetPlatform.macOS: platform = 'macos'; break;
          default: platform = 'unknown';
        }
      }
    }

    try {
      final metadata = <String, dynamic>{
        'auth_method': authMethod,
      };

      await _supabase.from('user_login_history').insert({
        'user_id': user.id,
        'auth_method': authMethod,
        'device_label': deviceLabel,
        'platform': platform,
        'login_at': DateTime.now().toIso8601String(),
        'metadata': metadata,
      });
    } catch (e) {
      debugPrint('AuthService login history error: $e');
    }
  }

  Future<bool> canUseBiometrics() async {
    final bool canAuthenticateWithBiometrics = await _auth.canCheckBiometrics;
    final bool canAuthenticate = canAuthenticateWithBiometrics || await _auth.isDeviceSupported();
    return canAuthenticate;
  }

  Future<void> saveCredentials(String email, String password) async {
    await _storage.write(key: 'user_email', value: email);
    await _storage.write(key: 'user_password', value: password);
    await _storage.write(key: 'biometric_enabled', value: 'true');
  }

  Future<void> recordPasswordLoginEvent() async {
    await _recordLoginEvent(authMethod: 'password');
  }

  Future<String?> getSavedEmail() async {
    return await _storage.read(key: 'user_email');
  }

  Future<bool> isBiometricEnabled() async {
    final enabled = await _storage.read(key: 'biometric_enabled');
    return enabled == 'true';
  }

  Future<bool> authenticateWithBiometrics() async {
    try {
      final bool didAuthenticate = await _auth.authenticate(
        localizedReason: 'Please authenticate to access Shiksha Niketan Portal',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,
        ),
      );
      
      if (didAuthenticate) {
        final email = await _storage.read(key: 'user_email');
        final password = await _storage.read(key: 'user_password');
        
        if (email != null && password != null) {
          final loginResponse = await _supabase.auth.signInWithPassword(
            email: email,
            password: password,
          );
          if (loginResponse.session != null) {
            await _clearManualLogout();
            await _recordLoginEvent(authMethod: 'biometric');
            return true;
          }
        }
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  Future<void> _clearManualLogout() async {
    await _storage.delete(key: 'manual_logout');
    debugPrint('AuthService: Manual logout flag cleared.');
  }

  Future<void> clearManualLogoutFlag() async => await _clearManualLogout();

  Future<void> disableBiometrics() async {
    await _storage.delete(key: 'biometric_enabled');
    await _storage.delete(key: 'user_email');
    await _storage.delete(key: 'user_password');
  }

  Future<void> systemReset() async {
    try {
      await _supabase.auth.signOut();
    } catch (_) {}
    await _storage.deleteAll();
  }

  Future<void> signOut() async {
    try {
      // Set flag so recovery layer doesn't immediately re-login
      await _storage.write(key: 'manual_logout', value: 'true');
      await _supabase.auth.signOut();
      debugPrint('AuthService: Manual logout successful.');
    } catch (e) {
      debugPrint('AuthService Logout Error: $e');
    }
  }

  Future<void> resetPassword(String email) async {
    await _supabase.auth.resetPasswordForEmail(email);
  }

  @deprecated
  Future<Map<String, dynamic>> requestOtp(String email) async {
    try {
      final response = await _supabase.functions.invoke(
        'whatsapp-manager',
        body: {'action': 'send_otp', 'email': email},
      );
      
      if (response.status == 200) {
        return {'success': true};
      } else {
        return {'success': false, 'error': response.data['error'] ?? 'Failed to send OTP'};
      }
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  @deprecated
  Future<bool> verifyOtpAndLogin(String email, String otp) async {
    try {
      final response = await _supabase.rpc(
        'verify_whatsapp_otp',
        params: {'target_email': email, 'input_token': otp},
      );

      if (response['success'] == true) {
        // Since custom OTP logic doesn't automatically log in via Supabase Auth,
        // we'll use a "magic link" or temporary password approach, or 
        // simply log them in using their existing credentials stored securely 
        // if they've logged in once before, OR perform a password-less sign in 
        // using the service role as a proxy.
        
        // For this implementation, we will assume the user has a valid profile
        // and we will search for their credentials in secure storage if they exist,
        // or prompt for password if this is a first-time setup.
        
        // IMPROVED APPROACH: Since we have verified the OTP, we can technically 
        // trust the session. In a full production app, you'd use Supabase OTP.
        // Here, we'll try to find stored credentials first.
        
        final storedEmail = await _storage.read(key: 'user_email');
        final storedPassword = await _storage.read(key: 'user_password');
        
        if (storedEmail == email && storedPassword != null) {
          await _supabase.auth.signInWithPassword(
            email: email,
            password: storedPassword,
          );
          return true;
        }
        
        // If no stored credentials, return success but the UI will need 
        // to handle the final step (e.g. prompt for first-time password)
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Verify OTP Error: $e');
      return false;
    }
  }

  /// Silently attempts to refresh the current session or re-authenticate using saved credentials.
  /// This ensures that 24/7 background processes (like WhatsApp broadcasts) don't fail due to 401 errors.
  Future<bool> refreshSessionOrLogin({bool forceClear = false, bool force = false}) async {
    if (_isRefreshing && !force) return true; // Already a refresh in progress - wait/skip
    _isRefreshing = true;

    try {
      if (forceClear || force) {
        await _clearManualLogout();
      }
      
      final isManual = await _storage.read(key: 'manual_logout');
      final session = _supabase.auth.currentSession;
      
      // Feature: Self-Healing Flag
      // If we have a valid session and it's not expired, AND we aren't forcing a refresh,
      // then we can safely assume we're good.
      if (session != null && !session.isExpired && !force) {
        if (isManual == 'true') {
          debugPrint('Auth Resilience: Stale manual logout flag detected during active session. Clearing...');
          await _clearManualLogout();
        }
        return true;
      }
      
      if (force) debugPrint('Auth Resilience: Force recovery requested.');

      // If we're here, either session is null OR it's expired.
      // Now we check if we should skip recovery based on intentional logout.
      if (isManual == 'true') {
        debugPrint('Auth Resilience: Recovery skipped (Manual Logout detected).');
        return false;
      }

      // 1. Try refreshing existing session (if it exists but is expired)
      // IF NOT FORCED: Refresh is a "soft" recovery. 
      // IF FORCED: We skip this and go straight to "hard" recovery (login) because the token is corrupted/rejected.
      if (session != null && !force) {
        debugPrint('Auth Resilience: Session expired, attempting soft refresh...');
        try {
          final refreshResponse = await StreamResilience.resilientAsync(
            () => _supabase.auth.refreshSession(),
            debugLabel: 'AuthSoftRefresh',
          );
          if (refreshResponse.session != null) {
            debugPrint('Auth Resilience: Soft refresh successful.');
            await _clearManualLogout();
            return true;
          }
        } catch (e) {
          debugPrint('Auth Resilience: Soft refresh failed: $e');
        }
      }

      // 2. Hard Recovery: Full login using secured credentials
      debugPrint('Auth Resilience: ${force ? "Forced" : "Recovery"} - attempting hard re-login...');
      final email = await _storage.read(key: 'user_email');
      final password = await _storage.read(key: 'user_password');

      if (email != null && password != null) {
        final loginResponse = await StreamResilience.resilientAsync(
          () => _supabase.auth.signInWithPassword(
            email: email.trim(),
            password: password.trim(),
          ),
          debugLabel: 'AuthHardRecovery',
        );
        
        if (loginResponse.session != null) {
          debugPrint('Auth Resilience: Hard re-login successful.');
          await _clearManualLogout();
          // Extended settle time for SDK internal state (helps prevent 401 on immediate follow-up calls)
          await Future.delayed(const Duration(milliseconds: 1000));
          return true;
        }

      }
      
      debugPrint('Auth Resilience: Silent recovery failed - no credentials or invalid.');
      return false;
    } catch (e) {
      debugPrint('Auth Resilience Error: $e');
      return false;
    } finally {
      _isRefreshing = false;
    }
  }
}
