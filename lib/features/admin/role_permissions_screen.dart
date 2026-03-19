import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/services/access_control_service.dart';
import '../../core/utils/responsive_util.dart';

class RolePermissionsScreen extends StatefulWidget {
  const RolePermissionsScreen({super.key});

  @override
  State<RolePermissionsScreen> createState() => _RolePermissionsScreenState();
}

class _RolePermissionsScreenState extends State<RolePermissionsScreen> {
  final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  String _selectedRole = 'teacher';

  // Available roles to configure
  final List<String> _roles = [
    'teacher',
    'accountant',
    'office_staff',
    'inventory_manager'
  ];

  // All system modules
  final List<String> _modules = [
    'Students',
    'Staff Finances',
    'Attendance IQ',
    'Asset & Charges',
    'Acad Years',
    'Broadcast',
    'Staff Intel',
    'Finance & Insights'
  ];

  // In-memory matrix: Map<Module, Map<PermissionType, bool>>
  Map<String, Map<String, bool>> _permissions = {};

  @override
  void initState() {
    super.initState();
    _loadPermissionsForRole(_selectedRole);
  }

  Future<void> _loadPermissionsForRole(String role) async {
    setState(() => _isLoading = true);
    try {
      final response =
          await _supabase.from('role_permissions').select().eq('role', role);

      // Initialize default flat state
      _permissions = {
        for (var m in _modules)
          m: {'can_view': false, 'can_edit': false, 'can_delete': false}
      };

      // Populate from DB
      for (var row in response) {
        final mod = row['module'] as String;
        if (_permissions.containsKey(mod)) {
          _permissions[mod] = {
            'can_view': row['can_view'] as bool? ?? false,
            'can_edit': row['can_edit'] as bool? ?? false,
            'can_delete': row['can_delete'] as bool? ?? false,
          };
        }
      }
    } catch (e) {
      debugPrint('Error loading permissions: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Failed to load permissions: $e'),
            backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _updatePermission(
      String module, String permissionType, bool value) async {
    // Optimistic UI update
    setState(() {
      _permissions[module]![permissionType] = value;
      // Auto-toggle dependencies:
      // If edit or delete is enabled, view MUST be enabled
      if (value &&
          (permissionType == 'can_edit' || permissionType == 'can_delete')) {
        _permissions[module]!['can_view'] = true;
      }
      // If view is disabled, edit and delete MUST be disabled
      if (!value && permissionType == 'can_view') {
        _permissions[module]!['can_edit'] = false;
        _permissions[module]!['can_delete'] = false;
      }
    });

    try {
      // Using manual select instead of upsert to bypass missing unique matrix constraints

      // Better upsert logic for UUID PK:
      final existing = await _supabase
          .from('role_permissions')
          .select('id')
          .eq('role', _selectedRole)
          .eq('module', module)
          .maybeSingle();

      if (existing != null) {
        await _supabase.from('role_permissions').update({
          'can_view': _permissions[module]!['can_view'],
          'can_edit': _permissions[module]!['can_edit'],
          'can_delete': _permissions[module]!['can_delete'],
        }).eq('id', existing['id']);
      } else {
        await _supabase.from('role_permissions').insert({
          'role': _selectedRole,
          'module': module,
          'can_view': _permissions[module]!['can_view'],
          'can_edit': _permissions[module]!['can_edit'],
          'can_delete': _permissions[module]!['can_delete'],
        });
      }

      // Force service to refresh
      await AccessControlService().initializePermissions(notifyListeners: true);
    } catch (e) {
      debugPrint('Error saving permission: $e');
      // Revert on failure
      await _loadPermissionsForRole(_selectedRole);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Failed to save: $e'), backgroundColor: Colors.red));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Column(
      children: [
        // Role Selector Tabs
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          decoration: BoxDecoration(
            border: Border(
                bottom:
                    BorderSide(color: Colors.white.withValues(alpha: 0.05))),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _roles.map((role) {
                final isSelected = _selectedRole == role;
                return Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: ChoiceChip(
                    label: Text(
                      role.replaceAll('_', ' ').toUpperCase(),
                      style: GoogleFonts.outfit(
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.w500,
                        color: isSelected ? Colors.black : Colors.white70,
                      ),
                    ),
                    selected: isSelected,
                    selectedColor: primaryColor,
                    backgroundColor: Colors.white.withValues(alpha: 0.05),
                    onSelected: (selected) {
                      if (selected && !isSelected) {
                        setState(() => _selectedRole = role);
                        _loadPermissionsForRole(role);
                      }
                    },
                  ),
                );
              }).toList(),
            ),
          ),
        ),

        // Content area
        Expanded(
          child: _isLoading
              ? Center(child: CircularProgressIndicator(color: primaryColor))
              : LayoutBuilder(
                  builder: (context, constraints) {
                    if (ResponsiveUtil.isDesktop(context)) {
                      return _buildDesktopTable(primaryColor);
                    } else if (ResponsiveUtil.isTablet(context)) {
                      return _buildTabletGrid(primaryColor);
                    } else {
                      return _buildMobileCards(primaryColor);
                    }
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildDesktopTable(Color primaryColor) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      children: [
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: DataTable(
              dataRowMinHeight: 60,
              dataRowMaxHeight: 60,
              headingTextStyle: GoogleFonts.outfit(
                color: Colors.white54,
                fontWeight: FontWeight.bold,
                fontSize: 12,
                letterSpacing: 1.5,
              ),
              dataTextStyle: GoogleFonts.outfit(color: Colors.white, fontSize: 13),
              dividerThickness: 1,
              columnSpacing: 48,
              horizontalMargin: 32,
              columns: const [
                DataColumn(label: Text('MODULE / FEATURE')),
                DataColumn(label: Text('VIEW (VISIBILITY)')),
                DataColumn(label: Text('EDIT (MODIFY)')),
                DataColumn(label: Text('DELETE (REMOVE)')),
              ],
              rows: _modules.map((module) {
                final perms = _permissions[module]!;
                return DataRow(
                  cells: [
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.widgets_outlined, size: 18, color: primaryColor.withValues(alpha: 0.5)),
                          const SizedBox(width: 16),
                          Text(module, style: const TextStyle(fontWeight: FontWeight.w500)),
                        ],
                      ),
                    ),
                    DataCell(_buildToggle(module, 'can_view', perms['can_view']!, primaryColor)),
                    DataCell(_buildToggle(module, 'can_edit', perms['can_edit']!, Colors.amber)),
                    DataCell(_buildToggle(module, 'can_delete', perms['can_delete']!, Colors.redAccent)),
                  ],
                );
              }).toList(),
            ),
          ),
        ),
        const SizedBox(height: 32),
        _buildInfoBox(),
      ],
    );
  }

  Widget _buildMobileCards(Color primaryColor) {
    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: _modules.length + 1,
      itemBuilder: (context, index) {
        if (index == _modules.length) return _buildInfoBox();
        final module = _modules[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: _PermissionCard(
            module: module,
            permissions: _permissions[module]!,
            primaryColor: primaryColor,
            onToggle: (key, val) => _updatePermission(module, key, val),
          ),
        );
      },
    );
  }

  Widget _buildTabletGrid(Color primaryColor) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final crossAxisCount = ResponsiveUtil.adaptiveGridCount(
              constraints.maxWidth,
              minTileWidth: 280,
              minCount: 1,
              maxCount: 3,
            );
            final cardHeight = crossAxisCount == 1 ? 208.0 : 236.0;
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
                mainAxisExtent: cardHeight,
              ),
              itemCount: _modules.length,
              itemBuilder: (context, index) {
                final module = _modules[index];
                return _PermissionCard(
                  module: module,
                  permissions: _permissions[module]!,
                  primaryColor: primaryColor,
                  onToggle: (key, val) => _updatePermission(module, key, val),
                );
              },
            );
          },
        ),
        const SizedBox(height: 24),
        _buildInfoBox(),
      ],
    );
  }

  Widget _buildInfoBox() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.blueAccent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blueAccent.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, color: Colors.blueAccent),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Role permissions are saved instantly. The Admin role has immutable implicit access to all modules and does not appear here.',
              style: GoogleFonts.outfit(color: Colors.white70, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToggle(String module, String key, bool value, Color activeColor) {
    return Switch(
      value: value,
      activeThumbColor: activeColor,
      activeTrackColor: activeColor.withValues(alpha: 0.2),
      inactiveTrackColor: Colors.white10,
      inactiveThumbColor: Colors.white38,
      onChanged: (v) => _updatePermission(module, key, v),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  final String module;
  final Map<String, bool> permissions;
  final Color primaryColor;
  final Function(String, bool) onToggle;

  const _PermissionCard({
    required this.module,
    required this.permissions,
    required this.primaryColor,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white.withValues(alpha: 0.05), Colors.white.withValues(alpha: 0.02)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.widgets_outlined, color: primaryColor, size: 20),
              const SizedBox(width: 12),
              Text(
                module,
                style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildMobileToggle('View Permission', permissions['can_view']!, primaryColor, (v) => onToggle('can_view', v)),
          _buildMobileToggle('Edit Permission', permissions['can_edit']!, Colors.amber, (v) => onToggle('can_edit', v)),
          _buildMobileToggle('Delete Permission', permissions['can_delete']!, Colors.redAccent, (v) => onToggle('can_delete', v)),
        ],
      ),
    );
  }

  Widget _buildMobileToggle(String label, bool value, Color color, Function(bool) onChanged) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          Transform.scale(
            scale: 0.8,
            child: Switch(
              value: value,
              activeThumbColor: color,
              activeTrackColor: color.withValues(alpha: 0.2),
              inactiveTrackColor: Colors.white10,
              inactiveThumbColor: Colors.white38,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}
