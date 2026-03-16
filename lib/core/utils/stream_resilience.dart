import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:rxdart/rxdart.dart';

/// Feature 25: Realtime Resilience Utility
/// Extension and Utility to provide automatic retries for Supabase streams 
/// during network hiccups (Error 1006).
abstract class StreamResilience {
  /// Robustly wraps a stream factory with automatic retry logic.
  /// Using a factory is CRITICAL for single-subscription streams (like Supabase),
  /// as they cannot be re-listened to once they fail.
  static Stream<T> resilientStream<T>(
    Stream<T> Function() factory, {
    String? debugLabel,
    int maxAttempts = 5,
    Duration initialDelay = const Duration(seconds: 2),
  }) {
    return Rx.retryWhen<T>(factory, (error, stackTrace) {
      final errorStr = error.toString();
      
      // specifically target WebSocket 1006 (Abnormal Closure),
      // common Windows/Mobile network timeout signatures,
      // and Supabase Realtime channelError (transient during reconnects).
      final lowerError = errorStr.toLowerCase();
      final isTransient = lowerError.contains('1006') || 
                          lowerError.contains('abnormal closure') ||
                          lowerError.contains('121') || 
                          lowerError.contains('semaphore') ||
                          lowerError.contains('socketexception') ||
                          lowerError.contains('timeout') ||
                          lowerError.contains('timedout') ||
                          lowerError.contains('clientexception') ||
                          lowerError.contains('connection closed') ||
                          lowerError.contains('channelerror');

      if (isTransient) {
        return Stream.value(null).delay(initialDelay);
      }
      
      // For non-transient errors (Auth/RLS/Schema), stop retrying and bubble it up.
      if (debugLabel != null) {
        debugPrint('Resilience ($debugLabel): Permanent Error caught, stopping stream: $error');
      }
      return Stream.error(error, stackTrace);
    }).asBroadcastStream();
  }

  /// Robustly wraps an async operation with automatic retry logic for transient errors.
  /// Useful for uploads, API calls, and other one-off tasks.
  static Future<T> resilientAsync<T>(
    Future<T> Function() action, {
    String? debugLabel,
    int maxAttempts = 3,
    Duration initialDelay = const Duration(seconds: 1),
  }) async {
    int attempts = 0;
    while (attempts < maxAttempts) {
      try {
        return await action();
      } catch (e) {
        attempts++;
        final errorStr = e.toString();
        
        // Similar transient error signatures as resilientStream
        final isTransient = errorStr.contains('1006') || 
                           errorStr.contains('Abnormal Closure') ||
                           errorStr.contains('121') || 
                           errorStr.contains('semaphore') ||
                           errorStr.contains('SocketException') ||
                           errorStr.contains('Timeout') ||
                           errorStr.contains('ClientException') ||
                           errorStr.contains('Connection closed');

        if (!isTransient || attempts >= maxAttempts) {
          rethrow;
        }

        if (debugLabel != null) {
          debugPrint('Resilience ($debugLabel): Transient error caught, retrying ($attempts/$maxAttempts): $e');
        }
        
        // Exponential backoff
        await Future.delayed(initialDelay * attempts);
      }
    }
    throw Exception('Failed after $maxAttempts attempts');
  }
}

extension StreamResilienceExtension<T> on Stream<T> {
  /// Wraps a stream with automatic retry logic.
  /// WARNING: Use StreamResilience.resilientStream instead for Supabase streams,
  /// as this extension might fail to re-listen to single-subscription streams.
  Stream<T> appResilientStream({
    String? debugLabel,
    int maxAttempts = 5,
    Duration initialDelay = const Duration(seconds: 2),
  }) {
    // Attempt to salvage by using Rx.defer if possible, but 
    // real fix is using the factory pattern above.
    return StreamResilience.resilientStream(
      () => this, 
      debugLabel: debugLabel,
      maxAttempts: maxAttempts,
      initialDelay: initialDelay,
    );
  }
}
