# UniServe

A Flutter Android application for campus room booking, maintenance reporting,
class schedules, attendance, announcements and student–staff communication.

[![UniServe product preview](app/promo/media/uniserve-product.gif)](app/promo/media/uniserve-product-silent.mp4)

[Watch the silent product film](app/promo/media/uniserve-product-silent.mp4)

## Features

- Student, Staff and Admin sign-in, password recovery and profile avatars.
- Room availability, one/two-hour reservations and cancellation before the start time.
- Maintenance reports with optional photos; owners may edit/delete submitted reports.
  Facilities work already assigned, in progress or resolved is protected from owner deletion.
- Private teacher-owned schedules, student enrolment and conflict checks.
- Persistent QR/six-digit attendance codes, class rosters and audited status corrections.
- Announcements, read state, community chat, private Student–Staff topics and reactions.
- Optional Android push notifications, booking reminders and human-reviewed AI drafts.
- Light, Dark and UniServe appearances with responsive cards and navigation.

Built with **Flutter (Dart), Riverpod and Supabase**; Firebase is optional for system push.

This is an academic prototype for evaluation and further development. Android is
the verified build target; iOS packaging has not been configured in this repository.

## Getting started

**Windows shortcut:** extract the entire repository and double-click
**START_HERE.bat**. Choose preview or import your own backend JSON, review license
prompts, and let it prepare tools, check the imported Supabase connection, build
a Debug APK and open Android Studio.
Compatible installed tools and verified ZIPs in Downloads are reused; interrupted
downloads can resume. Then choose a device and run **UniServe Ready**. See the
[setup assistant guide](app/docs/SETUP.md#windows-setup-assistant).

Requires **Flutter 3.47.9 / Dart 3.13.7**, Android Studio with Flutter/Dart plugins,
Android SDK 36, Build-Tools 36.0.0 and NDK 28.2.13676358. See the
[detailed installation guide](app/docs/SETUP.md) if these tools are not installed.

1. Download/clone this repository and open its **`app` folder** in Android Studio.
2. Create **`app/config/app_config.local.json`** using the example below. Enter the
   **Project URL** and **Publishable key** for the Supabase project you will use.
3. In Android Studio's terminal (working directory: `app`), run
   `flutter pub get --enforce-lockfile`.
4. Select the shared **UniServe** run configuration, choose an Android device and
   press **Run**. Its backend arguments are already included in the repository.

```json
{
  "SUPABASE_URL": "https://YOUR_PROJECT_REF.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "YOUR_SUPABASE_PUBLISHABLE_KEY"
}
```

The example is also available at
[`app/config/app_config.example.json`](app/config/app_config.example.json).
The real `app_config.local.json` is ignored by Git. No absolute path, original
computer folder or copy of another computer's SDK settings is required.

## Supabase connection

**Connect to the existing UniServe backend:** obtain its Project URL and client
Publishable key from the project maintainer, enter those two values in the JSON,
and sign in with an account already created on that project. A second computer
uses the same cloud database; it does **not** create another database or rerun SQL.
The actual connection values and passwords are not included in this repository.

**Create your own backend:** create a Supabase project, execute
[`app/supabase/fresh_install.sql`](app/supabase/fresh_install.sql) in its SQL Editor,
then create confirmed Auth users. This single SQL file contains migrations
001–033 in order. Use it **only for a new, empty project**; an existing deployment
applies only its missing files from `app/supabase/migrations/`.
See [backend setup](app/docs/supabase_setup.md) for Staff/Admin roles and recovery.

Find the Project URL in Supabase's **Connect** dialog and the Publishable key in
**Settings → API Keys**. Use a client Publishable key (or a legacy anon key),
never a secret/service-role key. Authorization is enforced by Auth and RLS.
See [Supabase's key guide](https://supabase.com/docs/guides/getting-started/api-keys).

From the `app` terminal, verify that your URL/key can reach Supabase Auth:

```sh
dart run tools/verify_supabase_connection.dart
```

Expected output: **Supabase project connection succeeded.** The check makes a
read-only Auth API request and never prints the key. It checks connectivity and
API-key acceptance; the target database must also be initialized and the sign-in
account valid. Internet access is required.

The shared **UniServe** configuration passes:

```text
--dart-define-from-file=config/app_config.local.json
```

If you create your own Flutter Run configuration, add that argument. Fully stop
and restart after editing the JSON. **UniServe UI preview** runs without backend
configuration and has sign-in disabled. Firebase is optional for basic usage;
[system push setup](app/docs/push_notifications_setup.md) uses your own Firebase project.

## Testing and APK builds

Run from `app`:

```sh
flutter analyze
flutter test
flutter build apk --debug --dart-define-from-file=config/app_config.local.json
```

APK: `app/build/app/outputs/flutter-apk/app-debug.apk`. Replace `--debug` with
`--release` for a local Release build. Evaluation builds currently use a debug
signing key; store distribution requires your own private release signing setup.

## Documentation

- [Android Studio installation and troubleshooting](app/docs/SETUP.md)
- [Supabase accounts, roles and optional services](app/docs/supabase_setup.md)
- [Database design](app/docs/database_design.md)
- [Security and configuration](SECURITY.md)

The application was checked with 144 Flutter tests and clean-source Debug/Release
builds. The Windows assistant passed 56 setup regression checks and a real isolated
installation of Git, Android Studio, Flutter, Android SDK and IDE plugins. A fresh
pub/Gradle cache produced a Debug APK, and the actual IDE opened the project with
**UniServe Ready** selected. Official installer archives were cached; installed
tools and dependency caches were isolated. This was an existing Windows host, not
a blank Windows VM or another physical PC. Android device execution remains a
separate check.

This academic project includes third-party licenses with its source. No blanket
license for the entire repository is currently declared.
