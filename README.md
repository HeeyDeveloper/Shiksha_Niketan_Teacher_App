# Shiksha Niketan Teacher App

<p align="center">
  <img src="https://raw.githubusercontent.com/HeeyDeveloper/Shiksha_Niketan_Teacher_App/main/assets/logo1.jpg" alt="Shiksha Niketan" width="112" />
</p>

<h3 align="center">A modern school staff portal built to simplify everyday school operations.</h3>

<p align="center">
  <strong>One workspace for school staff, academic coordination, attendance, administration, and day-to-day workflows.</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart&logoColor=white" alt="Dart" />
  <img src="https://img.shields.io/badge/Backend-Supabase-3ECF8E?logo=supabase&logoColor=white" alt="Supabase" />
  <img src="https://img.shields.io/badge/State-Riverpod-5147A3" alt="Riverpod" />
  <img src="https://img.shields.io/badge/Platforms-Android%20%7C%20iOS%20%7C%20Windows%20%7C%20Web-informational" alt="Platforms" />
</p>

---

## 📌 About the Project

**Shiksha Niketan Teacher App** is a Flutter-based staff and teacher portal designed to bring essential school operations into a single application. It provides role-aware access to tools for attendance, academic coordination, staff administration, fees, salary, inventory, notifications, and student-related workflows.

The project focuses on a consistent experience across supported Flutter platforms, secure account access, responsive layouts, and live backend data through Supabase.

> This repository contains the application source code and supporting database/setup assets. Actual access to modules and actions depends on the configured backend, database policies, assigned user role, and deployment environment.

## ✨ Main Modules

The source tree currently contains the following feature areas:

| Module | Purpose |
| --- | --- |
| 🔐 Authentication | Staff sign-in, session handling, and account access |
| 📊 Dashboard | Main staff portal workspace |
| 🗓️ Attendance | Attendance-related workflows and records |
| 📅 Calendar | School calendar and scheduled activities |
| 👨‍🎓 Students | Student-related information and workflows |
| 💰 Fees | Fee and invoice-related operations |
| 💼 Salary | Salary-related views and workflows |
| 🧾 Expenses | Expense management |
| 📦 Inventory | Inventory and stock-related workflows |
| 🔔 Notifications | In-app notification experience |
| 👤 Profile | Staff profile information |
| 🛠️ Administration | Administrative tools and access-controlled settings |

The exact functionality available to each user is controlled by application permissions and backend configuration.

## 🧰 Technology Stack

### Application
- **Flutter** — cross-platform application framework
- **Dart** — primary programming language
- **Material 3** — application UI foundation
- **Google Fonts** — typography
- **Flutter Riverpod** — state management and dependency access

### Backend and data
- **Supabase Flutter** — authentication, database access, and realtime client
- **PostgreSQL / Supabase SQL** — schema, policies, migrations, and database setup scripts
- **HTTP** — network requests
- **RxDart** — reactive stream utilities

### Supporting packages
The project also uses packages for secure local storage, biometric authentication, deep links, notifications, charts, PDF generation, spreadsheet/CSV handling, file selection, image picking, location, and file sharing. The authoritative dependency list is maintained in `pubspec.yaml`.

## 🖥️ Platform Support

The repository includes Flutter platform projects for:

- Android
- iOS
- Windows
- Web
- macOS

Build and runtime readiness may differ by platform. Some plugins and platform-specific capabilities require additional configuration. Linux support has not been confirmed from the current repository structure.

## 🚀 Getting Started

### 1. Prerequisites

Install the tools required for Flutter development:

- Flutter SDK compatible with the Dart constraint in `pubspec.yaml` (`>=3.0.0 <4.0.0`)
- Dart SDK (included with Flutter)
- Git
- Android Studio or another Android SDK setup for Android builds
- Xcode on macOS for iOS builds
- Visual Studio with the **Desktop development with C++** workload for Windows desktop builds

Check your environment:

```bash
flutter --version
dart --version
flutter doctor -v
```

### 2. Clone the repository

```bash
git clone https://github.com/HeeyDeveloper/Shiksha_Niketan_Teacher_App.git
cd Shiksha_Niketan_Teacher_App
```

### 3. Install dependencies

```bash
flutter pub get
```

### 4. Configure Supabase

The application reads these environment variables:

```env
SUPABASE_URL=https://YOUR_PROJECT_ID.supabase.co
SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY
```

Create a local `.env` file in the project root and add your project-specific values. The startup code also attempts to load `assets/.env` as a fallback.

**Important security notes:**
- Never commit real credentials, service-role keys, access tokens, or private configuration.
- Use only the Supabase public/anon key in a client application. Enforce authorization through Supabase Row Level Security (RLS) and backend policies.
- Never place a Supabase service-role key in the Flutter app or in a file bundled with the app.
- Confirm `.env` is ignored by Git before adding credentials.
- Do not treat a client-side role check as a security boundary; database policies must enforce access.

### 5. Configure the database

The `supabase/` directory contains SQL schema, setup, security, and migration scripts.

Before connecting a new environment:

1. Create or select the intended Supabase project.
2. Review the database schema and migration files.
3. Review RLS policies and security-related scripts.
4. Apply migrations in the intended order using your normal database change process.
5. Enable required Supabase Realtime publications for tables used by realtime features.
6. Create the required staff accounts and assign appropriate roles.
7. Verify the app's expected tables, columns, functions, and policies against the deployed database.

Do not run every SQL file blindly. Some files are incremental fixes, migrations, archived snapshots, or environment-specific scripts. Inspect each script and the target database state before applying it.

Useful repository references:
- [Supabase database scripts](supabase/)
- [Build instructions](BUILD_INSTRUCTIONS.md)

> **Configuration note:** The repository's existing `SETUP_GUIDE.md` contains Firebase-oriented instructions, while the current application entry point initializes Supabase. Treat that guide as potentially outdated and verify its instructions against the current code before using it.

### 6. Run the application

```bash
flutter run
```

To select a specific connected device:

```bash
flutter devices
flutter run -d <device_id>
```

If the application cannot connect to Supabase, verify the environment file, URL, anon key, network connectivity, and database configuration.

## 🏗️ Build Commands

### Android APK

```bash
flutter build apk --release
```

Expected output:

```text
build/app/outputs/flutter-apk/app-release.apk
```

For an Android App Bundle:

```bash
flutter build appbundle --release
```

### Windows

```bash
flutter build windows --release
```

### Web

```bash
flutter build web --release
```

### iOS (macOS only)

```bash
flutter build ios --release
```

For additional build notes, see [BUILD_INSTRUCTIONS.md](BUILD_INSTRUCTIONS.md).

## 🗂️ Project Structure

A simplified view of the repository:

```text
.
├── android/                  # Android platform project
├── ios/                      # iOS platform project
├── macos/                    # macOS platform project
├── windows/                  # Windows platform project
├── web/                      # Web platform project
├── assets/                   # Logos, icons, fonts, and app assets
├── lib/
│   ├── core/                 # App constants, config, navigation, utilities
│   ├── data/
│   │   ├── mappers/          # Data mapping
│   │   ├── models/           # Application data models
│   │   ├── repositories/     # Data access layer
│   │   └── services/         # Backend and application services
│   ├── features/
│   │   ├── admin/
│   │   ├── attendance/
│   │   ├── auth/
│   │   ├── calendar/
│   │   ├── dashboard/
│   │   ├── expense/
│   │   ├── fee/
│   │   ├── inventory/
│   │   ├── notifications/
│   │   ├── profile/
│   │   ├── salary/
│   │   └── student/
│   ├── widgets/              # Shared UI and application shell
│   └── main.dart             # Application entry point
├── supabase/                 # SQL schema, migrations, policies, functions
├── test/                     # Flutter tests
├── tools/                    # Project helper scripts
├── BUILD_INSTRUCTIONS.md
├── SETUP_GUIDE.md
├── pubspec.yaml
└── README.md
```

## 🔐 Authentication and Access

The app entry point initializes Supabase from environment configuration and starts the UI within a Riverpod `ProviderScope`. The authentication flow uses Supabase Auth and retrieves the signed-in user's profile to determine the application role.

The source also includes services for access-control initialization, secure local credential storage, biometric authentication, and session recovery.

For a production deployment:

- Use individual accounts for staff members.
- Assign the least-privileged role needed for each person.
- Enforce data access with RLS and backend authorization.
- Review account recovery, session expiry, and logout behaviour.
- Do not share staff credentials.
- Test permission boundaries with accounts from each role.

## 🎨 Interface and Design

The app currently starts in a dark Material 3 theme with a coffee-toned background and warm amber accent. It uses the Outfit font theme and includes responsive layout utilities for different screen sizes.

Application branding and assets are stored under `assets/`.

## 🧪 Tests and Code Quality

Run the Flutter test suite:

```bash
flutter test
```

Run static analysis:

```bash
flutter analyze
```

Format Dart files when contributing:

```bash
dart format .
```

Run these checks after making changes and review any platform-specific warnings separately.

## 🛠️ Troubleshooting

| Problem | Things to check |
| --- | --- |
| Supabase initialization fails | Check `.env`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and network access |
| Login fails | Confirm the account exists, password is correct, and Supabase Auth is configured |
| User sees the wrong modules | Check the profile role, app permissions, and corresponding RLS policies |
| Realtime updates do not appear | Confirm Realtime is enabled and the required tables are published |
| Build fails after dependency changes | Run `flutter clean`, then `flutter pub get`, and retry |
| A platform plugin fails | Verify that plugin supports the target platform and complete its native setup |

## 🤝 Contributing

Contributions that improve reliability, usability, accessibility, performance, or maintainability are welcome.

1. Fork the repository.
2. Create a focused branch:

   ```bash
   git checkout -b feature/your-change
   ```

3. Keep changes scoped and follow the existing project structure.
4. Run formatting, analysis, and relevant tests.
5. Submit a pull request with a clear description, screenshots for UI changes, and notes about database changes.

For database work, include the migration or SQL change required by the feature. Never include real credentials, private school data, or production records in commits, issues, or screenshots.

## 👨‍💻 About the Developer

<p align="center">
  <strong>Ayush Singh</strong><br/>
  <em>Lead Developer · Software Architect · Full-Stack & Cross-Platform Engineer</em>
</p>

I’m **Ayush Singh**, a developer focused on building practical software systems that solve real operational problems. My work spans cross-platform application development, backend architecture, database design, and modern web technologies.

I care about more than getting a screen to work. I focus on building applications that are maintainable, responsive, secure by design, and dependable in everyday use. This project reflects that approach: bringing school workflows together through a structured Flutter application backed by Supabase.

**Core areas of interest**
- Flutter and Dart application engineering
- Backend systems and API architecture
- Supabase, PostgreSQL, and data modelling
- React, Next.js, Node.js, and Python
- Application security, performance, and maintainable system design

<p align="center">
  <a href="https://github.com/HeeyDeveloper">GitHub Profile</a>
  ·
  <a href="https://github.com/HeeyDeveloper/Shiksha_Niketan_Teacher_App">Project Repository</a>
</p>

## 📄 License

No license file was present in the repository when this README was prepared. Unless a license is added, the project remains subject to the default copyright rules; reuse, modification, and redistribution are not automatically granted.

## 🙌 Acknowledgements

- The Flutter team and open-source Flutter package authors.
- Supabase and the PostgreSQL community.
- Everyone who contributes feedback, testing, and improvements to the project.

---

<p align="center">
  <strong>Built with care for better, simpler school operations.</strong><br/>
  <sub>Shiksha Niketan Teacher App · Maintained by Ayush Singh</sub>
</p>
