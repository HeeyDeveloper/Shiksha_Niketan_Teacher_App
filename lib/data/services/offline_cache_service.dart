import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Caches key dashboard data locally so the app works in low connectivity.
/// Data is automatically cached on every successful load, and served from
/// cache when the network is unreachable.
class OfflineCacheService {
  static const _prefix = 'offline_cache_';
  static const _timestampKey = 'offline_cache_timestamp';

  static final OfflineCacheService _instance = OfflineCacheService._();
  factory OfflineCacheService() => _instance;
  OfflineCacheService._();

  final _supabase = Supabase.instance.client;

  /// Check if Supabase is reachable with a lightweight query.
  Future<bool> isOnline() async {
    try {
      await _supabase.from('school_settings').select('id').limit(1).timeout(
        const Duration(seconds: 5),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Cache a list of maps for a given table key.
  Future<void> cacheData(String tableKey, List<Map<String, dynamic>> data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = jsonEncode(data);
      await prefs.setString('$_prefix$tableKey', jsonStr);
      await prefs.setString(_timestampKey, DateTime.now().toIso8601String());
    } catch (e) {
      debugPrint('OfflineCache: Failed to cache $tableKey: $e');
    }
  }

  /// Get cached data for a given table key. Returns null if no cache exists.
  Future<List<Map<String, dynamic>>?> getCachedData(String tableKey) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString('$_prefix$tableKey');
      if (jsonStr == null) return null;
      final List<dynamic> decoded = jsonDecode(jsonStr);
      return decoded.map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (e) {
      debugPrint('OfflineCache: Failed to read cache for $tableKey: $e');
      return null;
    }
  }

  /// Get the timestamp of the last successful cache.
  Future<String?> getLastCacheTime() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_timestampKey);
  }

  /// Fetch data from Supabase with automatic caching. Falls back to cache on failure.
  Future<List<Map<String, dynamic>>> fetchWithCache({
    required String tableKey,
    required Future<List<Map<String, dynamic>>> Function() fetcher,
  }) async {
    try {
      final data = await fetcher();
      await cacheData(tableKey, data);
      return data;
    } catch (e) {
      debugPrint('OfflineCache: Fetch failed for $tableKey, using cache. Error: $e');
      final cached = await getCachedData(tableKey);
      if (cached != null) {
        return cached;
      }
      rethrow;
    }
  }
}
