import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/services/admin_settings_provider.dart';
import '../../core/navigation/app_navigation_provider.dart';
import 'hr_management_screen.dart';
import 'hr_settings_screen.dart';
import 'role_permissions_screen.dart';
import 'whatsapp_message_logs_screen.dart';
import 'hr_compensation_settings_screen.dart';

class AdminSettingsScreen extends ConsumerStatefulWidget {
  const AdminSettingsScreen({super.key});
  @override
  ConsumerState<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}
class _AdminSettingsScreenState extends ConsumerState<AdminSettingsScreen> {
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
    if (!mounted) return;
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
    return _buildContent(context);
  }

  Widget _buildContent(BuildContext context) {
    return ListView(
        padding: const EdgeInsets.all(24.0),
        children: [
          _buildSectionHeader('Administrative Controls'),
          _buildAdminTile(
            context,
            'Role & Permission Management',
            'Configure RBAC matrix for all staff roles',
            Icons.security_rounded,
            Colors.blueAccent,
            () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.rolePermissions),
          ),
          _buildAdminTile(
            context,
            'HR Management',
            'Lifecycle hub: Onboarding, Appraisals, Exit',
            Icons.people_alt_rounded,
            Colors.orangeAccent,
            () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.hrManagement),
          ),
          _buildAdminTile(
            context,
            'HR Settings',
            'Modules, Templates, and WhatsApp Config',
            Icons.manage_accounts_rounded,
            Colors.tealAccent,
            () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.hrSettings),
          ),
          _buildAdminTile(
            context,
            'WhatsApp Message Logs',
            'Full audit trail of automated communications',
            Icons.message_rounded,
            Colors.greenAccent,
            () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.whatsappLogs),
          ),
          _buildAdminTile(
            context,
            'HR Performance & Rules',
            'Increment & Attendance logic configuration',
            Icons.analytics_rounded,
            Colors.purpleAccent,
            () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.hrCompensation),
          ),
          const SizedBox(height: 32),
          _buildSectionHeader('Campus Geofencing'),
          Card(
            color: Colors.white.withValues(alpha: 0.03),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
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
                    decoration:
                        const InputDecoration(labelText: 'Allowed Radius (m)'),
                    keyboardType: TextInputType.number,
                    controller: _radiusController,
                    onChanged: (v) => radius = double.tryParse(v) ?? radius,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          _buildSectionHeader('WiFi Networking'),
          Card(
            color: Colors.white.withValues(alpha: 0.03),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('Use BSSID (MAC)'),
                    subtitle: const Text('More secure than SSID Name'),
                    value: useBssid,
                    onChanged: (v) => setState(() => useBssid = v),
                  ),
                  TextField(
                    decoration: const InputDecoration(labelText: 'Allowed SSID'),
                    controller: _ssidController,
                    onChanged: (v) => ssid = v,
                  ),
                  TextField(
                    decoration:
                        const InputDecoration(labelText: 'Allowed BSSID'),
                    controller: _bssidController,
                    onChanged: (v) => bssid = v,
                  ),
                ],
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 18),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            onPressed: () async {
              await _saveSettings();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Settings saved')));
              }
            },
            child: Text(
              'Save All Settings',
              style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 40),
        ],
      );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16, left: 4),
      child: Text(
        title.toUpperCase(),
        style: GoogleFonts.outfit(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
          color: Colors.white54,
        ),
      ),
    );
  }

  Widget _buildAdminTile(
    BuildContext context,
    String title,
    String subtitle,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        color: Colors.white.withValues(alpha: 0.03),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
        ),
        child: ListTile(
          onTap: onTap,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          leading: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          title: Text(
            title,
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: Colors.white,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: GoogleFonts.outfit(
              fontSize: 13,
              color: Colors.white54,
            ),
          ),
          trailing:
              const Icon(Icons.chevron_right_rounded, color: Colors.white24),
        ),
      ),
    );
  }
}

