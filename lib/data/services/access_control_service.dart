import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';
import '../../core/utils/stream_resilience.dart';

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
  String? _currentUserRoleCache;
  String? _currentUserRoleUserId;
  final ValueNotifier<int> _permissionsVersionNotifier = ValueNotifier<int>(0);
  // ignore: cancel_subscriptions
  StreamSubscription<List<Map<String, dynamic>>>? _livePermissionsSubscription;
  String? _livePermissionsRole;

  bool get hasCachedPermissions => _permissionsCache.isNotEmpty;
  String? get currentUserRole => _currentUserRoleCache;
  ValueListenable<int> get permissionsVersionListenable => _permissionsVersionNotifier;

  static String normalizeRole(String role) => role.trim().toLowerCase().replaceAll(' ', '_');

  void primeCurrentUserRole(String? role, [String? userId]) {
    final trimmed = role?.trim();
    _currentUserRoleCache = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    _currentUserRoleUserId = userId;
  }

  void clearCaches() {
    unawaited(stopPermissionSync());
    _permissionsCache.clear();
    _currentUserRoleCache = null;
    _currentUserRoleUserId = null;
    _permissionsVersionNotifier.value++;
  }

  bool _isRecognizedRole(String normalizedRole) {
    if (normalizedRole.isEmpty) return false;
    if (_permissionsCache.containsKey(normalizedRole)) return true;
    final normalizedAllowedRoles =
        getAllowedRoles().map(normalizeRole).toSet();
    return normalizedAllowedRoles.contains(normalizedRole) ||
        normalizedRole == 'staff';
  }

  Future<void> initializePermissions({bool notifyListeners = false}) async {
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
        final role = normalizeRole((row['role'] as String?) ?? '');
        final module = row['module'] as String;
        
        _permissionsCache.putIfAbsent(role, () => {});
        _permissionsCache[role]![module] = {
          'can_view': row['can_view'] as bool? ?? false,
          'can_edit': row['can_edit'] as bool? ?? false,
          'can_delete': row['can_delete'] as bool? ?? false,
        };
      }
      debugPrint('AccessControlService: Initialized permissions for ${_permissionsCache.length} roles');
      if (notifyListeners) {
        _permissionsVersionNotifier.value++;
      }
    } catch (e) {
      debugPrint('AccessControlService Error: Failed to initialize permissions: $e');
    }
  }

  Future<void> startPermissionSync({String? role}) async {
    final normalizedRole = normalizeRole(
      role?.trim().isNotEmpty == true ? role!.trim() : (await getCurrentUserRole() ?? ''),
    );

    if (normalizedRole.isEmpty || normalizedRole == 'admin') {
      await stopPermissionSync();
      return;
    }

    if (_livePermissionsSubscription != null && _livePermissionsRole == normalizedRole) {
      return;
    }

    await stopPermissionSync();
    _livePermissionsRole = normalizedRole;

    final permissionsStream =
        (_supabase.from('role_permissions').stream(primaryKey: ['id']).eq('role', normalizedRole)
                as Stream<List<Map<String, dynamic>>>)
            .appResilientStream(debugLabel: 'RolePermissionsSync:$normalizedRole');

    _livePermissionsSubscription = permissionsStream.listen(
      (_) async {
        await initializePermissions(notifyListeners: true);
      },
      onError: (error) {
        debugPrint('AccessControlService Error: Live permission sync failed: $error');
      },
    );
  }

  Future<void> stopPermissionSync() async {
    final subscription = _livePermissionsSubscription;
    _livePermissionsSubscription = null;
    _livePermissionsRole = null;
    await subscription?.cancel();
  }

  Future<String?> getCurrentUserRole() async {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      _currentUserRoleCache = null;
      _currentUserRoleUserId = null;
      return null;
    }

    if (_currentUserRoleCache != null && _currentUserRoleUserId == user.id) {
      return _currentUserRoleCache;
    }

    try {
      final profile = await _supabase
          .from('profiles')
          .select('role')
          .eq('id', user.id)
          .maybeSingle();
      final role = (profile?['role'] as String?)?.trim();
      _currentUserRoleCache = role;
      _currentUserRoleUserId = user.id;
      return role;
    } catch (e) {
      debugPrint('AccessControlService Error: Failed to fetch current user role: $e');
      return null;
    }
  }

  // Legacy support for enum-based checks
  bool hasPermission(String role, UserPermission permission) {
    if (normalizeRole(role) == 'admin') return true;
    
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
    final normalizedRole = normalizeRole(role);
    
    // Admins always have all permissions
    if (normalizedRole == 'admin') return true;
    
    // If it's not a recognized role (and not admin), deny by default
    if (!_isRecognizedRole(normalizedRole)) {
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

  bool currentUserCanView(String module) {
    final role = _currentUserRoleCache;
    return role != null && role.isNotEmpty && canView(role, module);
  }

  bool currentUserCanEdit(String module) {
    final role = _currentUserRoleCache;
    return role != null && role.isNotEmpty && canEdit(role, module);
  }

  bool currentUserCanDelete(String module) {
    final role = _currentUserRoleCache;
    return role != null && role.isNotEmpty && canDelete(role, module);
  }

  List<String> getAllowedRoles() {
    return ['teacher', 'accountant', 'office_staff', 'inventory_manager'];
  }
}
