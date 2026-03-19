// ignore_for_file: provide_deprecation_message, unawaited_futures, unused_local_variable

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'view_arguments_provider.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart'; // For debugPrint
import '../../data/services/auth_service.dart';
import '../../data/services/access_control_service.dart';

/// Service to persist and recover navigation state
class NavigationPersistenceService {
  static const String _storageKey = 'nav_state';
  static const int _navStateVersion = 1;

  static Future<void> saveState(ViewState state) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final data = state.toJson();
      data['version'] = _navStateVersion;
      await prefs.setString(_storageKey, jsonEncode(data));
    } catch (e) {
      debugPrint('NAV PERSIST ERROR: Failed to save state: $e');
    }
  }

  static Future<ViewState?> restoreState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_storageKey);
      if (jsonStr == null) return null;

      final data = jsonDecode(jsonStr) as Map<String, dynamic>;
      
      // Version check: Ignore if version mismatch
      if (data['version'] != _navStateVersion) {
        debugPrint('NAV PERSIST: Version mismatch, ignoring saved state');
        return null;
      }

      return ViewState.fromJson(data);
    } catch (e) {
      debugPrint('NAV PERSIST ERROR: Failed to restore state: $e');
      return null;
    }
  }
}

enum ViewId {
  dashboard,
  attendanceIntelligence,
  staffIntel,
  students,
  academicYears,
  financeInsights,
  broadcast,
  staffAlerts,
  assetCharges,
  materialsList,
  pendingDistribution,
  inventoryTransactions,
  calendar,
  exportData,
  adminSettings,
  staffFinances,
  billingSettings,
  rolePermissions,
  hrManagement,
  hrSettings,
  whatsappLogs,
  hrCompensation,
  
  // Teacher Specific
  markPresence,
  myDocuments,
  personalInfo,
  leavePortal,
  leaveHistory,
  myAttendance,
  salaryPreview,
  advanceSalary,
  deductionsAppeals,
  myPerformance,
  salaryGrowth,
  staffRegistration,
  adminAttendanceEditor,
  feeManagement,
  chargesPanel,
  
  // Student Views
  studentProfile,
  feeHistory,
  studentPromotion,
  
  // Inventory Views
  inventoryDashboard,
  addEditMaterial,
  
  // Additional Views
  leaveApplication,
  attendanceCorrectionReview,
  adminLeaveManagement,
  forgotPassword,
  staffActivityHistory,
  expense,
  submitResignation,
  adminResignationManagement,
  submitPurchaseRequest,
  myPurchaseRequests,
  careerHub,
  shiftSwap,
}

/// Interface for type-safe arguments per view
abstract class ViewArguments {
  const ViewArguments();
  Map<String, dynamic> toJson();
  // Subclasses MUST implement:
  // factory ViewArguments.fromJson(Map<String, dynamic> json)
}

/// Lightweight UI state for persistence (scroll offsets, etc.)
class ViewMetadata {
  final double? scrollOffset;
  final Map<String, dynamic>? extra;
  const ViewMetadata({this.scrollOffset, this.extra});

  Map<String, dynamic> toJson() => {
    'scrollOffset': scrollOffset,
    if (extra != null) 'extra': extra,
  };

  factory ViewMetadata.fromJson(Map<String, dynamic> json) => ViewMetadata(
    scrollOffset: (json['scrollOffset'] as num?)?.toDouble(),
    extra: json['extra'] as Map<String, dynamic>?,
  );
}

/// Represents a specific point in the navigation history
class ViewState {
  final ViewId viewId;
  final ViewArguments? arguments;
  final DateTime timestamp;
  final ViewMetadata metadata;

  ViewState({
    required this.viewId,
    this.arguments,
    DateTime? timestamp,
    this.metadata = const ViewMetadata(),
  }) : timestamp = timestamp ?? DateTime.now();

  Map<String, dynamic> toJson() => {
    'viewId': viewId.name,
    if (arguments != null) 'arguments': arguments!.toJson(),
    'metadata': metadata.toJson(),
    'timestamp': timestamp.toIso8601String(),
  };

  factory ViewState.fromJson(Map<String, dynamic> json) {
    final viewId = ViewId.values.firstWhere(
      (e) => e.name == json['viewId'],
      orElse: () => ViewId.dashboard,
    );
    
    final argData = json['arguments'] as Map<String, dynamic>?;
    ViewArguments? args;
    
    if (argData != null) {
      // Argument Restoration Registry
      switch (viewId) {
        case ViewId.studentProfile:
          args = StudentProfileArgs.fromJson(argData);
          break;
        case ViewId.staffRegistration:
          args = StaffRegistrationArgs.fromJson(argData);
          break;
        default:
          args = null;
      }
    }

    return ViewState(
      viewId: viewId,
      arguments: args,
      timestamp: DateTime.parse(json['timestamp']),
      metadata: ViewMetadata.fromJson(json['metadata'] as Map<String, dynamic>),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ViewState &&
          runtimeType == other.runtimeType &&
          viewId == other.viewId &&
          arguments == other.arguments;

  @override
  int get hashCode => viewId.hashCode ^ (arguments?.hashCode ?? 0);

  ViewState copyWith({
    ViewId? viewId,
    ViewArguments? arguments,
    ViewMetadata? metadata,
  }) {
    return ViewState(
      viewId: viewId ?? this.viewId,
      arguments: arguments ?? this.arguments,
      timestamp: timestamp,
      metadata: metadata ?? this.metadata,
    );
  }
}

/// Type-safe arguments for Student Profile
class StudentProfileArgs extends ViewArguments {
  final String studentId;
  final String studentName;

  const StudentProfileArgs({required this.studentId, required this.studentName});

  @override
  Map<String, dynamic> toJson() => {
    'studentId': studentId,
    'studentName': studentName,
  };

  factory StudentProfileArgs.fromJson(Map<String, dynamic> json) => StudentProfileArgs(
    studentId: json['studentId'] ?? '',
    studentName: json['studentName'] ?? '',
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StudentProfileArgs &&
          runtimeType == other.runtimeType &&
          studentId == other.studentId &&
          studentName == other.studentName;

  @override
  int get hashCode => studentId.hashCode ^ studentName.hashCode;
}

/// Type-safe arguments for Staff Registration
class StaffRegistrationArgs extends ViewArguments {
  final String? initialName;
  final String? initialEmail;
  final String? initialRole;

  const StaffRegistrationArgs({this.initialName, this.initialEmail, this.initialRole});

  @override
  Map<String, dynamic> toJson() => {
    if (initialName != null) 'initialName': initialName,
    if (initialEmail != null) 'initialEmail': initialEmail,
    if (initialRole != null) 'initialRole': initialRole,
  };

  factory StaffRegistrationArgs.fromJson(Map<String, dynamic> json) => StaffRegistrationArgs(
    initialName: json['initialName'],
    initialEmail: json['initialEmail'],
    initialRole: json['initialRole'],
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StaffRegistrationArgs &&
          runtimeType == other.runtimeType &&
          initialName == other.initialName &&
          initialEmail == other.initialEmail &&
          initialRole == other.initialRole;

  @override
  int get hashCode => initialName.hashCode ^ initialEmail.hashCode ^ initialRole.hashCode;
}

class AppNavigationState {
  @deprecated
  final ViewId currentView;
  
  @deprecated
  final List<ViewId> history;

  final ViewState currentViewState;
  final List<ViewState> stack;

  AppNavigationState({
    required this.currentViewState,
    this.stack = const [],
  })  : currentView = currentViewState.viewId,
        history = stack.map((s) => s.viewId).toList();

  AppNavigationState copyWith({
    ViewState? currentViewState,
    List<ViewState>? stack,
  }) {
    return AppNavigationState(
      currentViewState: currentViewState ?? this.currentViewState,
      stack: stack ?? this.stack,
    );
  }
}

class NavigationGuardResult {
  final bool allowed;
  final ViewId? redirectTo;
  final ViewArguments? redirectArgs;
  final String? message;
  const NavigationGuardResult({required this.allowed, this.redirectTo, this.redirectArgs, this.message});
  
  static const success = NavigationGuardResult(allowed: true);
}

class _ViewPermissionRequirement {
  final String module;
  final String permissionType;

  const _ViewPermissionRequirement(this.module, {this.permissionType = 'can_view'});
}

const Set<ViewId> _adminOnlyViews = {
  ViewId.exportData,
  ViewId.adminSettings,
  ViewId.rolePermissions,
  ViewId.hrManagement,
  ViewId.hrSettings,
  ViewId.whatsappLogs,
  ViewId.hrCompensation,
  ViewId.billingSettings,
  ViewId.staffRegistration,
};

const Map<ViewId, _ViewPermissionRequirement> _viewPermissionRequirements = {
  ViewId.staffFinances: _ViewPermissionRequirement('Staff Finances'),
  ViewId.attendanceIntelligence: _ViewPermissionRequirement('Attendance IQ'),
  ViewId.adminAttendanceEditor: _ViewPermissionRequirement('Attendance IQ', permissionType: 'can_edit'),
  ViewId.attendanceCorrectionReview: _ViewPermissionRequirement('Attendance IQ', permissionType: 'can_edit'),
  ViewId.staffIntel: _ViewPermissionRequirement('Staff Intel'),
  ViewId.adminLeaveManagement: _ViewPermissionRequirement('Staff Intel', permissionType: 'can_edit'),
  ViewId.adminResignationManagement: _ViewPermissionRequirement('Staff Intel', permissionType: 'can_edit'),
  ViewId.staffActivityHistory: _ViewPermissionRequirement('Staff Intel', permissionType: 'can_view'),
  ViewId.students: _ViewPermissionRequirement('Students'),
  ViewId.studentProfile: _ViewPermissionRequirement('Students'),
  ViewId.feeHistory: _ViewPermissionRequirement('Students'),
  ViewId.studentPromotion: _ViewPermissionRequirement('Students', permissionType: 'can_edit'),
  ViewId.academicYears: _ViewPermissionRequirement('Acad Years'),
  ViewId.financeInsights: _ViewPermissionRequirement('Finance & Insights'),
  ViewId.expense: _ViewPermissionRequirement('Finance & Insights', permissionType: 'can_edit'),
  ViewId.feeManagement: _ViewPermissionRequirement('Staff Finances', permissionType: 'can_edit'),
  ViewId.broadcast: _ViewPermissionRequirement('Broadcast'),
  ViewId.assetCharges: _ViewPermissionRequirement('Asset & Charges'),
  ViewId.inventoryDashboard: _ViewPermissionRequirement('Asset & Charges'),
  ViewId.materialsList: _ViewPermissionRequirement('Asset & Charges'),
  ViewId.pendingDistribution: _ViewPermissionRequirement('Asset & Charges'),
  ViewId.inventoryTransactions: _ViewPermissionRequirement('Asset & Charges'),
  ViewId.addEditMaterial: _ViewPermissionRequirement('Asset & Charges', permissionType: 'can_edit'),
  ViewId.chargesPanel: _ViewPermissionRequirement('Asset & Charges', permissionType: 'can_edit'),
};

Future<NavigationGuardResult> evaluateRolePermissionForView(
  ViewState destination,
) async {
  final acs = AccessControlService();
  final role = await acs.getCurrentUserRole();
  if (role == null) return NavigationGuardResult.success;

  final normalizedRole = AccessControlService.normalizeRole(role);
  if (normalizedRole == 'admin') return NavigationGuardResult.success;

  if (!acs.hasCachedPermissions) {
    await acs.initializePermissions();
  }

  if (_adminOnlyViews.contains(destination.viewId)) {
    return const NavigationGuardResult(
      allowed: false,
      redirectTo: ViewId.dashboard,
      message: 'Admin access required',
    );
  }

  final requirement = _viewPermissionRequirements[destination.viewId];
  if (requirement == null) {
    return NavigationGuardResult.success;
  }

  final allowed =
      acs.checkPermission(role, requirement.module, requirement.permissionType);
  if (allowed) return NavigationGuardResult.success;

  return const NavigationGuardResult(
    allowed: false,
    redirectTo: ViewId.dashboard,
    message: 'Permission denied',
  );
}

/// Base class for navigation guards
abstract class NavigationGuard {
  Future<NavigationGuardResult> canNavigate(ViewState destination, Ref ref);
}

/// Standard Auth Guard: Ensures user is authenticated
class AuthGuard extends NavigationGuard {
  @override
  Future<NavigationGuardResult> canNavigate(ViewState destination, Ref ref) async {
    // Whitelist views that don't need auth
    if (destination.viewId == ViewId.forgotPassword) return NavigationGuardResult.success;

    final authService = AuthService();
    final session = authService.currentUser;
    
    if (session == null) {
      return const NavigationGuardResult(
        allowed: false,
        redirectTo: ViewId.forgotPassword, // Or some login-related view if exists
        message: 'Authentication required',
      );
    }
    return NavigationGuardResult.success;
  }
}

/// Standard Role Guard: Ensures user has permission for the view
class RoleGuard extends NavigationGuard {
  @override
  Future<NavigationGuardResult> canNavigate(ViewState destination, Ref ref) async {
    return evaluateRolePermissionForView(destination);
  }
}

class AppNavigationNotifier extends StateNotifier<AppNavigationState> {
  final Ref ref;
  
  // Track redirects to prevent infinite loops
  int _redirectCount = 0;
  static const int _maxRedirects = 3;

  // List of guards to execute in order
  final List<NavigationGuard> _guards = [];

  AppNavigationNotifier(this.ref) : super(AppNavigationState(
    currentViewState: ViewState(viewId: ViewId.dashboard),
    stack: [ViewState(viewId: ViewId.dashboard)],
  )) {
    // Register standard guards
    registerGuard(AuthGuard());
    registerGuard(RoleGuard());
  }

  void registerGuard(NavigationGuard guard) {
    _guards.add(guard);
  }

  /// Standard navigation with backward compatibility
  void navigateTo(ViewId viewId, {Map<String, dynamic>? arguments, bool clearHistory = false}) {
    // Legacy argument support via viewArgumentsProvider
    if (arguments != null) {
      ref.read(viewArgumentsProvider.notifier).setArguments(viewId.name, arguments);
    }

    final newState = ViewState(
      viewId: viewId,
      // We don't have a typed argument here, so it remains null for now 
      // Screens will still pull from viewArgumentsProvider for legacy support
    );

    _executeNavigation(newState, replace: false, clearStack: clearHistory);
  }

  /// Advanced navigation with full ViewState control
  void navigateToViewState(ViewState viewState, {bool replace = false, bool clearStack = false}) {
    _executeNavigation(viewState, replace: replace, clearStack: clearStack);
  }

  Future<void> _executeNavigation(ViewState destination, {bool replace = false, bool clearStack = false}) async {
    if (state.currentViewState == destination && !clearStack) return;

    // Execute guards in order
    for (final guard in _guards) {
      final result = await guard.canNavigate(destination, ref);
      if (!result.allowed) {
        debugPrint('NAV GUARD BLOCKED: ${destination.viewId} -> ${result.message ?? "Unauthorized"}');
        
        if (result.redirectTo != null) {
          _redirectCount++;
          if (_redirectCount > _maxRedirects) {
            debugPrint('NAV CRITICAL: Infinite redirect loop detected. Falling back to Dashboard.');
            _performSync(ViewState(viewId: ViewId.dashboard), clearStack: true);
            return;
          }

          final redirectState = ViewState(viewId: result.redirectTo!, arguments: result.redirectArgs);
          _performSync(redirectState, replace: true);
          return;
        }
        
        // If not allowed and no redirect, just stop
        return;
      }
    }

    // Reset redirect count on successful navigation
    _redirectCount = 0;

    _performSync(destination, replace: replace, clearStack: clearStack);
    
    // Log navigation
    debugPrint('NAV: ${destination.viewId} (Stack Depth: ${state.stack.length})');
  }

  Future<void> _performSync(ViewState destination, {bool replace = false, bool clearStack = false}) async {
    List<ViewState> newStack;
    if (clearStack) {
      newStack = [destination];
    } else if (replace) {
      newStack = List<ViewState>.from(state.stack);
      if (newStack.isNotEmpty) newStack.removeLast();
      newStack.add(destination);
    } else {
      newStack = List<ViewState>.from(state.stack)..add(destination);
    }

    state = state.copyWith(
      currentViewState: destination,
      stack: newStack,
    );

    // Persist state asynchronously
    await NavigationPersistenceService.saveState(destination);
  }

  Future<void> restoreSession() async {
    final savedState = await NavigationPersistenceService.restoreState();
    if (savedState != null) {
      _executeNavigation(savedState, clearStack: true);
    }
  }

  /// Safe deep link parsing with fallback to Dashboard
  Future<void> handleDeepLink(Uri uri) async {
    final newState = tryParseDeepLink(uri);
    if (newState != null) {
      _executeNavigation(newState, clearStack: true);
    } else {
      debugPrint('NAV: Deep link parsing failed for $uri. Falling back to Dashboard.');
      _executeNavigation(ViewState(viewId: ViewId.dashboard), clearStack: true);
    }
  }

  ViewState? tryParseDeepLink(Uri uri) {
    try {
      final path = uri.path;
      final segments = uri.pathSegments;
      if (segments.isEmpty) return null;

      final viewName = segments.first;
      final viewId = ViewId.values.firstWhere(
        (e) => e.name == viewName,
        orElse: () => ViewId.dashboard,
      );

      // Example parsing for studentProfile: /studentProfile?studentId=123
      if (viewId == ViewId.studentProfile) {
        final studentId = uri.queryParameters['studentId'];
        if (studentId != null) {
          return ViewState(
            viewId: ViewId.studentProfile,
            arguments: StudentProfileArgs(studentId: studentId, studentName: 'Student'),
          );
        }
      }

      return ViewState(viewId: viewId);
    } catch (e) {
      return null;
    }
  }

  void goBack() {
    if (state.stack.length <= 1) return;
    
    final newStack = List<ViewState>.from(state.stack);
    newStack.removeLast();
    final previousState = newStack.last;
    
    state = state.copyWith(
      currentViewState: previousState,
      stack: newStack,
    );
  }
  
  void reset(ViewId initialView) {
    final initial = ViewState(viewId: initialView);
    state = AppNavigationState(
      currentViewState: initial,
      stack: [initial],
    );
  }
}

final appNavigationProvider = StateNotifierProvider<AppNavigationNotifier, AppNavigationState>((ref) {
  return AppNavigationNotifier(ref);
});
