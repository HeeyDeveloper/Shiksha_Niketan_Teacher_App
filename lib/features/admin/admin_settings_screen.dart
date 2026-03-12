import 'package:flutter/material.dart';
import '../../data/services/admin_settings_provider.dart';

class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> {
  double latitude = 25.8617;
  double longitude = 84.9575;
  double radius = 100.0;
  String ssid = 'YOUR_CAMPUS_WIFI_SSID';
  String bssid = 'YOUR_CAMPUS_WIFI_BSSID';
  bool useBssid = false;

  final _latController = TextEditingController();
  final _lngController = TextEditingController();
  final _radiusController = TextEditingController();
  final _ssidController = TextEditingController();
  final _bssidController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final settings = await AdminSettingsProvider.loadSettings();
    setState(() {
      latitude = settings['latitude'] ?? latitude;
      longitude = settings['longitude'] ?? longitude;
      radius = settings['radius'] ?? radius;
      ssid = settings['ssid'] ?? ssid;
      bssid = settings['bssid'] ?? bssid;
      useBssid = settings['useBssid'] ?? useBssid;
      _latController.text = latitude.toString();
      _lngController.text = longitude.toString();
      _radiusController.text = radius.toString();
      _ssidController.text = ssid;
      _bssidController.text = bssid;
    });
  }

  Future<void> _saveSettings() async {
    final settings = {
      'latitude': latitude,
      'longitude': longitude,
      'radius': radius,
      'ssid': ssid,
      'bssid': bssid,
      'useBssid': useBssid,
    };
    await AdminSettingsProvider.saveSettings(settings);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Admin Settings')),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: ListView(
          children: [
            const Text('Campus Location', style: TextStyle(fontWeight: FontWeight.bold)),
            TextField(
              decoration: const InputDecoration(labelText: 'Latitude'),
              keyboardType: TextInputType.number,
              controller: _latController,
              onChanged: (v) => latitude = double.tryParse(v) ?? latitude,
            ),
            TextField(
              decoration: const InputDecoration(labelText: 'Longitude'),
              keyboardType: TextInputType.number,
              controller: _lngController,
              onChanged: (v) => longitude = double.tryParse(v) ?? longitude,
            ),
            TextField(
              decoration: const InputDecoration(labelText: 'Allowed Radius (meters)'),
              keyboardType: TextInputType.number,
              controller: _radiusController,
              onChanged: (v) => radius = double.tryParse(v) ?? radius,
            ),
            const SizedBox(height: 24),
            const Text('WiFi Settings', style: TextStyle(fontWeight: FontWeight.bold)),
            SwitchListTile(
              title: const Text('Use BSSID (MAC) instead of SSID'),
              value: useBssid,
              onChanged: (v) => setState(() => useBssid = v),
            ),
            TextField(
              decoration: const InputDecoration(labelText: 'Allowed SSID'),
              controller: _ssidController,
              onChanged: (v) => ssid = v,
            ),
            TextField(
              decoration: const InputDecoration(labelText: 'Allowed BSSID'),
              controller: _bssidController,
              onChanged: (v) => bssid = v,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () async {
                await _saveSettings();
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Settings saved')));
              },
              child: const Text('Save Settings'),
            ),
          ],
        ),
      ),
    );
  }
}
