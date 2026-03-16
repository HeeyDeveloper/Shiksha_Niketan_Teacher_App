import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';

enum UserPermission {
  manageStudents,
  manageStaff,
  manageAttendance,
  manageFinances,
  manageAcademicYears,
  manageInventory,
  manageEvents,
  sendBroadcasts,
}

class AccessControlService {
  static final AccessControlService _instance = AccessControlService._internal();
  factory AccessControlService() => _instance;
  AccessControlService._internal();

  final _supabase = Supabase.instance.client;
  
  // Cache for module permissions: role -> moduleName -> {can_view, can_edit, can_delete}
  final Map<String, Map<String, Map<String, bool>>> _permissionsCache = {};

  Future<void> initializePermissions() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        debugPrint('AccessControlService: Skip init - No user logged in');
        return;
      }

      final response = await _supabase.from('role_permissions').select();
      
      if (response.isEmpty) {
        debugPrint('AccessControlService Warning: No permissions found in DB. RLS might be blocking fetch.');
        // Don't clear if we already have data, might be a transient failure
        if (_permissionsCache.isNotEmpty) return;
      }

      _permissionsCache.clear();
      for (var row in response) {
        final role = (row['role'] as String).toLowerCase();
        final module = row['module'] as String;
        
        _permissionsCache.putIfAbsent(role, () => {});
        _permissionsCache[role]![module] = {
          'can_view': row['can_view'] as bool? ?? false,
          'can_edit': row['can_edit'] as bool? ?? false,
          'can_delete': row['can_delete'] as bool? ?? false,
        };
      }
      debugPrint('AccessControlService: Initialized permissions for ${_permissionsCache.length} roles');
    } catch (e) {
      debugPrint('AccessControlService Error: Failed to initialize permissions: $e');
    }
  }

  // Legacy support for enum-based checks
  bool hasPermission(String role, UserPermission permission) {
    if (role.toLowerCase() == 'admin') return true;
    
    // Lazy init check: if cache is empty but user is logged in, try to catch up
    if (_permissionsCache.isEmpty && _supabase.auth.currentUser != null) {
      initializePermissions(); 
    }

    String module;
    switch (permission) {
      case UserPermission.manageFinances:
        module = 'Staff Finances';
      case UserPermission.manageAttendance:
        module = 'Attendance IQ';
      case UserPermission.manageStaff:
        module = 'Staff Intel';
      case UserPermission.manageStudents:
        module = 'Students';
      case UserPermission.manageAcademicYears:
        module = 'Acad Years';
      case UserPermission.manageInventory:
        module = 'Asset & Charges';
      case UserPermission.sendBroadcasts:
        module = 'Broadcast';
      default:
        return false;
    }
    
    return canView(role, module);
  }

  // No longer hard-coding "Always Show" modules. 
  // All module visibility now strictly follows the Admin -> Role Permissions settings.
  static const Set<String> _protectedStaffModules = {};

  // New granular check
  bool checkPermission(String role, String module, String permissionType) {
    final normalizedRole = role.toLowerCase();
    
    // Admins always have all permissions
    if (normalizedRole == 'admin') return true;
    
    // Recognized staff roles (supporting names with spaces)
    final staffRoles = [
      'teacher', 
      'accountant', 
      'office staff', 
      'office_staff', 
      'inventory manager', 
      'inventory_manager', 
      'staff'
    ];
    
    // If it's not a recognized role (and not admin), deny by default
    if (!staffRoles.contains(normalizedRole)) {
      debugPrint('AccessControl: Role $role is not a recognized staff role. Denying access.');
      return false;
    }

    // SYSTEM POLICY fallback value: Core staff modules are visible by default
    final bool systemDefault = (permissionType == 'can_view' && _protectedStaffModules.contains(module));

    // If cache is empty (e.g., still loading), return system default temporarily
    if (_permissionsCache.isEmpty) {
      if (_supabase.auth.currentUser != null) {
        initializePermissions(); // Async fetch in background
      }
      return systemDefault;
    }

    final rolePerms = _permissionsCache[normalizedRole];
    // If we have data for this role
    if (rolePerms != null) {
      final modulePerms = rolePerms[module];
      // IF an explicit entry exists for this module in DB, IT TAKES OVER (Priority #1)
      if (modulePerms != null) {
        final value = modulePerms[permissionType];
        if (value != null) return value;
      }
    }
    
    // Otherwise, fallback to System Policy default (Priority #2)
    return systemDefault;
  }

  bool canView(String role, String module) => checkPermission(role, module, 'can_view');
  bool canEdit(String role, String module) => checkPermission(role, module, 'can_edit');
  bool canDelete(String role, String module) => checkPermission(role, module, 'can_delete');

  List<String> getAllowedRoles() {
    return ['teacher', 'accountant', 'office_staff', 'inventory_manager'];
  }
}
