import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConstants {
  static String get schoolName => dotenv.env['SCHOOL_NAME'] ?? "Shiksha Niketan";
  static const String schoolAddress = "House No.- 22, Amnour - Taraiya Road, Near HP Gas Depot, Rampur Mahesh, Saran, Bihar, 841424";
  static const String contactNumber = "+91-8800358114";
  static const String schoolEmail = "niketansiksha24@gmail.com";
  
  // Default values
  static double get defaultLat => double.tryParse(dotenv.env['SCHOOL_LAT'] ?? '') ?? 25.8617;
  static double get defaultLng => double.tryParse(dotenv.env['SCHOOL_LNG'] ?? '') ?? 84.9575;
  static double get allowedRadius => double.tryParse(dotenv.env['ALLOWED_RADIUS'] ?? '') ?? 50.0;
  static String get currencySymbol => dotenv.env['CURRENCY_SYMBOL'] ?? "₹";
  
  // Shift & Attendance Rules
  static const int shiftStartHour = 7;
  static const int shiftStartMinute = 30;
  static const int shiftEndHour = 14;
  static const int shiftEndMinute = 0;
  static const int gracePeriodMinutes = 15;
  static const double movementDeductionAmount = 100.0;
  static const double movementThresholdMeters = 20.0;
}

class DatabaseTables {
  static const String profiles = 'profiles';
  static const String academicYears = 'academic_years';
  static const String attendance = 'attendance';
  static const String shifts = 'shifts';
  static const String students = 'students';
  static const String chargesPanel = 'charges_panel';
  static const String feeInvoices = 'fee_invoices';
  static const String salaries = 'salaries';
  static const String expenses = 'expenses';
  static const String auditLogs = 'audit_logs';
  static const String notifications = 'notifications';
  static const String campusEvents = 'campus_events';
  static const String eventTypes = 'event_types';
}
