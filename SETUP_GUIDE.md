# Shiksha Niketan Staff Portal - Firebase Setup Guide

This guide will help you set up the Shiksha Niketan School ERP system using Flutter and Firebase Free Tier.

## 1. Firebase Project Setup

1. Go to [Firebase Console](https://console.firebase.google.com/).
2. Create a new project called "Shiksha Niketan".
3. **Authentication**: Enable Email/Password login.
4. **Firestore Database**: 
   - Create a database in "Production mode" or "Test mode".
   - Select a location (e.g., `asia-south1` for India).
5. **Storage**: Enable Firebase Storage for uploading photos/receipts.

## 2. FlutterFire Configuration

1. Install the Firebase CLI: `npm install -g firebase-tools`.
2. Login: `firebase login`.
3. Install FlutterFire CLI: `dart pub global activate flutterfire_cli`.
4. From your project root, run:
   ```bash
   flutterfire configure
   ```
   Select your project and platforms (Android, iOS). This will generate `lib/firebase_options.dart`.

## 3. Database Rules (Firestore)

Update your Firestore rules to protect data:

```javascript
service cloud.firestore {
  match /databases/{database}/documents {
    match /profiles/{userId} {
      allow read: if true;
      allow write: if request.auth != null && request.auth.uid == userId;
    }
    match /{document=**} {
      allow read, write: if request.auth != null && get(/databases/$(database)/documents/profiles/$(request.auth.uid)).data.role == 'admin';
    }
  }
}
```

## 4. Key Configurations

- **First Admin**: Create a user via the app/console, then go to the `profiles` collection in Firestore and manually add a field `role: "admin"` to that user's document.
- **Academic Year**: An Admin must create an Academic Year document in the `academic_years` collection before checking in.

## 5. Automation (Cloud Functions - Optional)

For "Auto-Absent" and "Monthly Fee Generation" to work automatically (even when the app is closed), you should deploy two **Cloud Functions** (requires Firebase Blaze plan, but usually stays within free usage limits).
Alternatively, these can be triggered manually by the Admin from the "Admin Panel" in the app.
