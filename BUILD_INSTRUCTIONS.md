# Build Instructions

To build the release version of the Shiksha Niketan Staff Portal:

## Android Build

1. Ensure you have the `android` folder configured.
2. Run the following command in the terminal:
   ```bash
   flutter build apk --release
   ```
   This will generate a release APK at `build/app/outputs/flutter-apk/app-release.apk`.

## iOS Build (MacOS Only)

1. Open the project in Xcode if necessary.
2. Run:
   ```bash
   flutter build ios --release
   ```

## Security Recommendations

- Before building, ensure you have replaced the dummy Supabase URL and keys in `lib/main.dart` or `.env`.
- Obfuscate your code to prevent reverse engineering:
  ```bash
  flutter build apk --obfuscate --split-debug-info=/<project-name>/debug-info
  ```
