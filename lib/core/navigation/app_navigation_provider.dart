import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'view_arguments_provider.dart';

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
}

class AppNavigationState {
  final ViewId currentView;
  final List<ViewId> history;

  AppNavigationState({
    required this.currentView,
    this.history = const [],
  });

  AppNavigationState copyWith({
    ViewId? currentView,
    List<ViewId>? history,
  }) {
    return AppNavigationState(
      currentView: currentView ?? this.currentView,
      history: history ?? this.history,
    );
  }
}

class AppNavigationNotifier extends StateNotifier<AppNavigationState> {
  final Ref ref;
  AppNavigationNotifier(this.ref) : super(AppNavigationState(currentView: ViewId.dashboard));

  void navigateTo(ViewId viewId, {Map<String, dynamic>? arguments, bool clearHistory = false}) {
    if (state.currentView == viewId) return;

    if (arguments != null) {
      ref.read(viewArgumentsProvider.notifier).setArguments(viewId.name, arguments);
    }
    
    final newHistory = clearHistory ? <ViewId>[] : List<ViewId>.from(state.history)..add(state.currentView);
    state = state.copyWith(
      currentView: viewId,
      history: newHistory,
    );
  }

  void goBack() {
    if (state.history.isEmpty) return;
    
    final newHistory = List<ViewId>.from(state.history);
    final previousView = newHistory.removeLast();
    
    state = state.copyWith(
      currentView: previousView,
      history: newHistory,
    );
  }
  
  void reset(ViewId initialView) {
    state = AppNavigationState(currentView: initialView);
  }
}

final appNavigationProvider = StateNotifierProvider<AppNavigationNotifier, AppNavigationState>((ref) {
  return AppNavigationNotifier(ref);
});
