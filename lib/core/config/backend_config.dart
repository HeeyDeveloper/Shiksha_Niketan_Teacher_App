/// Enterprise Backend Configuration
/// Provides granular feature flags for staggered rollout of Edge Functions
class BackendConfig {
  static const bool useEdgeSalary = true; // Default to false for safe rollout
  static const bool useEdgeAttendance = false;
  static const bool useEdgeLeave = false;
  
  static const String logicVersion = '1.0.0';
  
  // Timeout settings
  static const Duration functionTimeout = Duration(seconds: 30);
}
