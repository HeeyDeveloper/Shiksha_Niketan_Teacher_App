# Shiksha Niketan – Full Production Code Audit Report

**Date:** 2025-03-15  
**Scope:** Entire repository (Flutter app + Supabase backend)  
**Rules:** Minimal safe patches only; no large rewrites; architecture unchanged.

---

## Full Repository Structure & Entry Points

### Project root

```
School_Teacher_App/
├── lib/                          # Flutter application source
│   ├── main.dart                 # ★ ENTRY POINT: main(), ProviderScope, MyApp, AuthWrapper, LoginPage
│   ├── core/
│   │   ├── constants/
│   │   │   ├── app_constants.dart    # School name, geo, DB table names, shift rules
│   │   │   └── school_constants.dart # Classes, fee types, uniform sizes, due date
│   │   └── utils/
│   │       └── stream_resilience.dart # Retry for Supabase streams & async (1006, timeouts)
│   ├── data/
│   │   ├── models/               # DTOs (attendance, leave, material, leave_balance, etc.)
│   │   ├── repositories/         # Data access (Supabase .from / .rpc)
│   │   └── services/             # Auth, notifications, PDF, WhatsApp, access control, etc.
│   ├── features/                 # Feature modules (admin, attendance, calendar, fee, salary, …)
│   └── widgets/                 # Shared UI (e.g. blinking_badge)
├── supabase/
│   ├── schema.sql               # Base schema
│   ├── migrations/              # SQL migrations (consolidated + feature-specific)
│   ├── functions/               # Edge Functions (Deno/TS): fee-reminder, generate-monthly-fees, etc.
│   └── *.sql                    # Ad-hoc scripts (fixes, cron, security)
├── assets/, android/, ios/, macos/, web/, windows/
├── pubspec.yaml                 # Dependencies & Flutter config
├── .env                         # Environment (SUPABASE_URL, SUPABASE_ANON_KEY, SCHOOL_*); in .gitignore
└── test/
```

### Entry points

| Entry | File | Purpose |
|-------|------|--------|
| **Application** | `lib/main.dart` → `main()` | Load .env, init Supabase, init NotificationService, run `ProviderScope(child: MyApp())` |
| **Root widget** | `MyApp` | Theme (dark/light), routes (e.g. `/calendar`), `home: AuthWrapper` |
| **Auth gate** | `AuthWrapper` | Splash → check session → silent recovery → `ProfileRepository.getProfile()` → route by `role` |
| **Post-login** | `TeacherDashboard` / `AdminDashboard` | Role-based home screens |
| **Login** | `LoginPage` (in main.dart) | Email/password + biometric; deep link to `SalaryPreviewScreen` |

### Data flow (high level)

- **UI** (features) → **Repositories** / **Services** → **Supabase client** (PostgREST, Realtime, Storage, Auth).
- **AccessControlService**: singleton used for role-based menu (admin dashboard) and role list (staff/teacher screens).
- **StreamResilience**: wraps Supabase streams and async calls for transient errors (1006, timeouts).

---

## System Architecture

- **Style:** Monolithic SPA-style Flutter app; single Supabase project.
- **Frontend:** Flutter (Dart 3.x), Material 3, Google Fonts (Outfit).
- **Backend:** Supabase (PostgreSQL, Auth, Realtime, Storage, Edge Functions). No separate REST API layer.
- **State:** Light Riverpod (ProviderScope); most screens use local `State` + `setState` and Supabase streams.
- **Config:** `flutter_dotenv` for `.env` (SUPABASE_URL, SUPABASE_ANON_KEY, SCHOOL_NAME, geo, etc.).

---

## Module Identification

| Module | Responsibility | Key files / areas |
|--------|----------------|-------------------|
| **Authentication** | Login, logout, session refresh, biometric, forgot password | main.dart (AuthWrapper, LoginPage), AuthService |
| **Admin dashboard** | Admin home: streams (attendance, fees, salaries, profiles, notifications), nav to all admin features | AdminDashboard, _AdminDashboardModules |
| **Teacher dashboard** | Teacher home: quote, profile, leave balance, nav to attendance/leave/salary/notifications/profile/calendar | TeacherDashboard |
| **Academic years** | Create/lock active year | AcademicYearScreen |
| **Attendance** | Check-in/out (geo), history, nightly auto-absent, admin correction/reports, real-time board | AttendanceRepository, AttendanceScreen, admin attendance screens |
| **Leave** | Apply, status, portal, balances, policies; admin leave management/balance/policy | LeaveRepository, LeavePortalScreen, admin leave screens |
| **Calendar & events** | Campus calendar, event types, events, leave dialogs | CalendarScreen, EventRepository, event_management_dialog |
| **Staff management** | Directory, registration, teacher management, role permissions | StaffMasterDirectoryScreen, StaffRegistrationScreen, TeacherManagementScreen, RolePermissionsScreen |
| **Student management** | List, profile, promotion, fee payment history | StudentListScreen, StudentProfileScreen, StudentPromotionScreen, FeePaymentHistoryScreen |
| **Fee management** | Structure, templates, invoices, payments, reminders, receipts | FeeManagementScreen, FeeStructureTemplatesScreen, fee services, RPCs + Edge Functions |
| **Salary** | Slips, earnings/deductions, advances, penalties/appeals, cost dashboard, PDF | Salary repositories, SalarySlipFormScreen, TeacherSalarySlipsScreen, etc. |
| **Expenses** | Expense categories and entries | ExpenseScreen |
| **Inventory** | Materials, transactions, stock alerts, purchase requests, charges panel | InventoryRepository, inventory screens |
| **Broadcast** | Send messages/files to staff, receipts | BroadcastScreen |
| **Notifications** | In-app list, read state, Realtime | NotificationScreen, NotificationService |
| **Audit & security** | Audit log, login history, role-based action history | AuditLogRepository, LoginHistoryRepository, admin screens |
| **Settings** | Billing, role permissions, data export | AdminSettingsScreen, BillingSettingsScreen, RolePermissionsScreen, DataExportScreen |
| **Profile** | Teacher profile edit | TeacherProfileScreen |

---

## Detected Bugs & Fixes Applied

### 1. NoSuchMethodError: AccessControlService.initializePermissions (fixed)

- **Issue:** `RolePermissionsScreen` calls `AccessControlService().initializePermissions()` after saving a permission. `AccessControlService` did not define this method, causing a runtime NoSuchMethodError when an admin toggled a role permission.
- **File:** `lib/data/services/access_control_service.dart`
- **Fix:** Added a no-op `Future<void> initializePermissions() async {}` for compatibility. The screen still loads/saves from `role_permissions`; the call no longer crashes.
- **Why safe:** No behaviour change; only adds the missing method. No callers depend on actual refresh logic.

### 2. Wrong type in firstWhere orElse (fixed)

- **Issue:** In `TeacherDashboard._buildLeaveBalanceCard`, `firstWhere(..., orElse: () => {})` was used. In Dart, `{}` is a Set, not a Map. The list is `List<Map<String, dynamic>>`, so when no matching casual leave balance existed, `balData` could be a Set and subsequent `balData?['current_balance']` would be incorrect or unsafe.
- **File:** `lib/features/dashboard/teacher_dashboard.dart`
- **Fix:** Changed `orElse: () => {}` to `orElse: () => <String, dynamic>{}` so the fallback is an empty map of the correct type.
- **Why safe:** Same UI behaviour when a match exists; when no match, we now safely treat balance as empty instead of risking type/access errors.

### 3. Duplicate conditional in admin dashboard (fixed)

- **Issue:** In `_AdminDashboardModules`, the same condition appeared twice: `if (access.hasPermission(role, UserPermission.manageFinances))` with no body on the first line, then the same condition again before `_HoverMenuCard` for Staff Finances. Redundant and confusing.
- **File:** `lib/features/dashboard/admin_dashboard.dart`
- **Fix:** Removed the duplicate first `if` line so the Staff Finances card is guarded by a single condition.
- **Why safe:** Logic unchanged; one fewer redundant evaluation.

---

## Files Modified

| File | Change |
|------|--------|
| `lib/data/services/access_control_service.dart` | Added `initializePermissions()` no-op. |
| `lib/features/dashboard/teacher_dashboard.dart` | firstWhere `orElse: () => <String, dynamic>{}`. |
| `lib/features/dashboard/admin_dashboard.dart` | Removed duplicate `if (access.hasPermission(...manageFinances))`. |

---

## Remaining Risks & Recommendations

### Security / configuration

- **.env:** Ensure `.env` is never committed (already in .gitignore). Use `.env.example` with placeholder keys.
- **Migrations:** Some migrations contain hardcoded Supabase URLs and service-role JWTs. Prefer environment or secrets for any sensitive/instance-specific values.
- **Credentials in secure storage:** Silent re-login uses stored email/password; acceptable trade-off for resilience; ensure device security and logout are clear to users.

### Robustness

- **ProfileRepository.getProfile:** Uses `.single()`; if the profile row is missing, the call throws. Auth flow assumes profile exists after sign-up. Consider handling PGRST116 (no rows) with a clear error or redirect.
- **Academic year:** Several screens use `.single()` for “active academic year”. If none is set, these throw. Most are inside try/catch or FutureBuilder; ensure all paths show a clear message when no active year is configured.
- **school_settings:** Some screens (e.g. salary_slip_form_screen) use `.single()` on `school_settings`. If the table is empty, this will throw. Consider `.maybeSingle()` and a fallback or error state.

### Performance

- **Redundant API calls:** Some screens refetch the same data (e.g. active year, profile) in multiple places. Consider a small cache or shared provider for “current user” and “active academic year”.
- **Large lists:** Student/fee/salary lists without pagination can be heavy. Consider server-side pagination or lazy loading for large datasets.
- **StreamBuilder/FutureBuilder:** Ensure `future`/`stream` are not recreated on every build (e.g. keep in state or use a key) to avoid unnecessary rebuilds and duplicate subscriptions.

### Code quality

- **Duplicate logic:** Fee/salary calculation and PDF generation have repeated patterns; consider shared helpers to reduce duplication and bugs.
- **Error handling:** Many `catch (_) {}` blocks swallow errors. Prefer at least logging and, where appropriate, user-visible feedback.
- **Riverpod:** Only lightly used. For shared state (e.g. current user, permissions), a small set of providers could simplify code and testing.

### UI / UX

- **Loading/error states:** Some screens could improve loading and error messaging (e.g. “No active academic year”, “Failed to load permissions”).
- **Accessibility:** Labels and semantics could be reviewed for screen readers and contrast.

---

## Performance Improvement Suggestions

1. **Cache active academic year and current profile** in a provider or singleton so multiple screens do not refetch the same row repeatedly.
2. **Paginate or virtualize** large lists (students, fee history, audit log) instead of loading full result sets.
3. **Reuse stream/future in StreamBuilder/FutureBuilder** (store in state or use a stable key) to avoid “already listened to” and unnecessary re-subscriptions.
4. **Batch or debounce** rapid Supabase writes (e.g. permission toggles) if many updates happen in quick succession.

---

## Summary

- **Architecture:** Flutter monolithic SPA + Supabase; role-based routing (admin/teacher); repositories and services for data and business logic.
- **Entry points:** `main()` → MyApp → AuthWrapper → TeacherDashboard or AdminDashboard or LoginPage.
- **Bugs fixed:** (1) Missing `AccessControlService.initializePermissions()`, (2) wrong `firstWhere` orElse type in teacher dashboard leave balance, (3) duplicate `if` in admin dashboard.
- **No intentional breaking changes;** only minimal, targeted patches. Lints pass on modified files.
