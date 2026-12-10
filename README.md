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

This is an academic prototype for evaluation and further development. Android is
the verified build target; iOS packaging has not been configured in this repository.

## Start in Android Studio

### 1. Install the tools

The tested toolchain is **Flutter 3.47.9 / Dart 3.13.7**, Android SDK Platform 36,
Gradle 9.3.1 and Android Gradle Plugin 9.1.0. Install **Flutter 3.47.9**, Android
Studio and its Flutter/Dart plugins. Newer Flutter versions may require a coordinated
Android plugin upgrade; Flutter 3.50.0 cannot use the current AGP 9.1.0 combination.
Use Android Studio's bundled JDK, or another JDK 17+ compatible with the pinned
Gradle/Android plugin versions. Android devices require API 24 or later.

In Android Studio's SDK Manager install Android SDK Platform 36, the corresponding
Build-Tools, Android SDK Platform-Tools and Command-line Tools. Add Flutter's `bin`
folder to PATH, restart the terminal, then run:

```sh
flutter --version
flutter doctor -v
flutter doctor --android-licenses
```

Resolve Android toolchain/license errors before continuing. Package restoration
and the first Gradle build require access to pub.dev, Google's Android repositories
and Maven Central. Never copy another computer's `local.properties` or Gradle cache.

### 2. Clone and open the Flutter project

```sh
git clone https://github.com/TrezzyCode/smart-campus-facility-management.git
cd smart-campus-facility-management/app
flutter pub get
```

In Android Studio choose **Open** and select the **`app` folder**, containing
`pubspec.yaml`. Do not select only `app/android`. If prompted, select your own
Flutter SDK under **Settings → Languages & Frameworks → Flutter**.

### 3. Configure your own backend

Create a Supabase project, enable Email/Password authentication and apply the SQL
files in `app/supabase/migrations/` in filename order, **001 through 033**. Existing
installations should apply only missing migrations, without rerunning their initial
setup. See [backend setup](app/docs/supabase_setup.md) for accounts and optional services.

Copy `app/config/app_config.example.json` to `app/config/app_config.local.json`.
Replace its placeholders with your own project's HTTPS URL and client publishable
key. The local file is ignored by Git. Never put service-role keys, private signing
keys or Firebase service-account credentials in the app.

### 4. Run the application

Select **Run → Edit Configurations → + → Flutter** (or the shared **UniServe**
configuration). Set the Dart entrypoint to `app/lib/main.dart`; the working directory
must be `app`. Add the following **Additional run args**:

```text
--dart-define-from-file=config/app_config.local.json
```

Create an Android emulator in Device Manager or connect a physical Android device
with USB debugging enabled. Select it and run the configuration.

The same command from a terminal opened in `app` is:

```sh
flutter devices
flutter run --dart-define-from-file=config/app_config.local.json
```

After changing compile-time configuration, stop and restart the application; hot
reload cannot add missing backend settings. Without backend configuration the UI
can launch, but sign-in remains disabled rather than connecting to a shared account.

### 5. Optional push notifications

Firebase is optional for basic app use. To enable Android system push, create your
own Firebase Android app using package ID `com.smartcampus.smart_campus_app`, download
its `google-services.json` and place it at `app/android/app/google-services.json`.
This file is intentionally not tracked. Without it, push registration is skipped
and other Supabase-backed features remain available.

Follow [push setup](app/docs/push_notifications_setup.md) to configure server-side
credentials and scheduled delivery. Core in-app notifications do not need Firebase.

## Build and check

From `app`:

```sh
flutter analyze
flutter test
flutter build apk --debug --dart-define-from-file=config/app_config.local.json
```

The APK is `app/build/app/outputs/flutter-apk/app-debug.apk`. For a release build:

```sh
flutter build apk --release --dart-define-from-file=config/app_config.local.json
```

Release signing currently uses the development key; configure your own private
release keystore before store distribution. Keystores and signing settings must
remain outside version control.

### One-click APK export on Windows

Keep `export_apk.bat`, `scripts/` and `app/` together. Install the prerequisites
above and create your own local backend JSON, then double-click `export_apk.bat`.
The window stays open for its result and the output folder opens after success.

The launcher prefers Flutter 3.47.9 from saved local settings, the project's SDK,
FVM, PATH or nearby Flutter installations. If it cannot find the tested SDK, select
its folder when prompted. You can also choose it explicitly (example path):

```bat
export_apk.bat -FlutterPath "D:\SDKs\flutter_3.47.9"
```

The chosen path is saved only in ignored `app/.local/export-settings.json`, so each
computer can have a different SDK location. `UNISERVE_FLUTTER_BAT` is another
explicit override. No developer-specific path is built into the exporter.

Useful terminal options:

```bat
export_apk.bat -Check -NoPause
export_apk.bat -Mode debug -NoPause -NoOpen
```

`-Check` validates the SDK and configuration without restoring packages or building.
Default mode is release. Build logs are local under `app/.local/export-logs/`.
The script refuses an incompatible SDK or a server secret in the client config;
it does not bypass Gradle dependency validation or silently upgrade the lockfile.
A compatible Android SDK/JDK, licenses and network access are still required on
another Windows computer. The batch launcher is Windows-specific; other operating
systems use the Flutter commands above with the tested SDK.


## Troubleshooting

| Symptom | Check |
| --- | --- |
| Sign-in disabled / backend not configured | Open `app`, create the local JSON and use the run arguments above; fully restart. |
| Dart SDK constraint or dependency resolution error | Check the Flutter/Dart versions; restore with `flutter pub get`, keeping `pubspec.lock`. |
| Android SDK or license error | Run `flutter doctor -v`; install Platform 36/build tools and accept licenses. |
| Gradle Java incompatibility | Select a compatible Gradle JDK in Android Studio; do not copy machine-specific settings. |
| Missing database function | Apply all pending SQL migrations, including 033 for maintenance updates. |
| Report cannot be edited/deleted | Only its owner can modify a submitted report; assigned/in-progress/resolved reports are protected. |
| Authentication works but no notifications arrive | Distinguish in-app notices from optional FCM; verify your own Firebase/backend setup and device permission. |

## Verification

This source snapshot was checked with a clean project export: dependency restoration,
static analysis, **143 automated Flutter tests** and an Android Debug build without
private configuration or Firebase settings. A local PostgreSQL fixture also installs
all 33 migrations in order and passes 22 maintenance permission/function checks.
These checks do not replace testing a separately configured backend and physical device.

## Repository layout

```text
app/lib/                    Flutter application
app/assets/                 Current branding, fonts and textures
app/shaders/                Background rendering
app/test/                   Automated tests
app/config/                 Configuration example; real settings stay local
app/supabase/migrations/    Ordered database history
app/supabase/functions/     Optional server-side AI and push services
app/docs/                   Setup, schema and third-party licenses
app/promo/media/            Product GIF and silent MP4
```

See [security guidance](SECURITY.md) before deploying with real users. The application
uses third-party packages, fonts and components under their own licenses, included
with the project. No blanket license for the entire repository is currently declared.
