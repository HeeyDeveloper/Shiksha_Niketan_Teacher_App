import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AdminSettingsProvider {
  static const _keys = [
    'latitude',
    'longitude',
    'radius',
    'ssid',
    'bssid',
    'useBssid',
  ];

  static Future<Map<String, dynamic>> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final supabase = Supabase.instance.client;
    final settings = <String, dynamic>{};
    try {
      final rows = await supabase.from('app_settings').select('key, value');
      for (final k in _keys) {
        final row = rows.firstWhere(
          (r) => r['key'] == k,
          orElse: () => <String, dynamic>{},
        );
        if (row.isNotEmpty) {
          settings[k] = _parseValue(k, row['value']);
          await prefs.setString('admin_$k', row['value']);
        } else {
          settings[k] = _getLocal(prefs, k);
        }
      }
    } catch (_) {
      // Fallback to local
      for (final k in _keys) {
        settings[k] = _getLocal(prefs, k);
      }
    }
    return settings;
  }

  static Future<void> saveSettings(Map<String, dynamic> settings) async {
    final prefs = await SharedPreferences.getInstance();
    final supabase = Supabase.instance.client;
    for (final k in _keys) {
      final v = settings[k];
      if (v != null) {
        await prefs.setString('admin_$k', v.toString());
        try {
          await supabase.from('app_settings').upsert({
            'key': k,
            'value': v.toString(),
            'updated_at': DateTime.now().toIso8601String(),
          });
        } catch (_) {}
      }
    }
  }

  static dynamic _getLocal(SharedPreferences prefs, String k) {
    final v = prefs.getString('admin_$k');
    return _parseValue(k, v);
  }

  static dynamic _parseValue(String k, String? v) {
    if (v == null) return null;
    if (k == 'latitude' || k == 'longitude' || k == 'radius') {
      return double.tryParse(v);
    }
    if (k == 'useBssid') {
      return v == 'true';
    }
    return v;
  }
}
