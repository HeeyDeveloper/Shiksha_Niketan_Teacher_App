
enum UserPermission {
  manageStaff,
  manageStudents,
  manageAttendance,
  manageFinances,
  manageInventory,
  manageAcademicYears,
  sendBroadcasts,
}

class AccessControlService {
  static final AccessControlService _instance = AccessControlService._internal();
  factory AccessControlService() => _instance;
  AccessControlService._internal();

  final Map<String, Set<UserPermission>> _rolePermissions = {
    'admin': UserPermission.values.toSet(),
    'teacher': {
      UserPermission.manageStudents,
      UserPermission.manageAttendance,
      UserPermission.sendBroadcasts,
    },
    'accountant': {
      UserPermission.manageFinances,
      UserPermission.manageStudents, // Need student info for fees
    },
    'office_staff': {
      UserPermission.manageStudents,
      UserPermission.manageAttendance,
    },
    'inventory_manager': {
      UserPermission.manageInventory,
    },
  };

  bool hasPermission(String role, UserPermission permission) {
    final permissions = _rolePermissions[role.toLowerCase()];
    if (permissions == null) return false;
    return permissions.contains(permission);
  }

  Set<UserPermission> getPermissions(String role) {
    return _rolePermissions[role.toLowerCase()] ?? {};
  }

  List<String> getAllowedRoles() {
    return _rolePermissions.keys.where((role) => role != 'admin').toList();
  }
}
