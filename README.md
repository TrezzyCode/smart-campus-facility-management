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
Studio and its Flutter/Dart plugins. On Windows, also install **Git for Windows**
(the Flutter SDK uses Git even when the app was downloaded as a ZIP). Older releases are available in the
[Flutter SDK archive](https://docs.flutter.dev/install/archive). Newer Flutter versions may require a coordinated
Android plugin upgrade; Flutter 3.50.0 cannot use the current AGP 9.1.0 combination.
Use Android Studio's bundled JDK; this checkout was built with bundled OpenJDK 25.
AGP requires at least JDK 17, and the JDK must also be compatible with Gradle 9.3.1.
Select the JDK on your own machine, rather than copying a path from another PC.
Android devices require API 24 or later.

In Android Studio's **Tools → SDK Manager**, install:

- **SDK Platforms:** Android SDK Platform **36**.
- **SDK Tools:** Android SDK Build-Tools **36.0.0**, Platform-Tools and Command-line Tools.
- **SDK Tools → Show Package Details → NDK (Side by side): 28.2.13676358**.
  The Android build explicitly selects this NDK through Flutter's Gradle extension.
  Installing only the latest NDK does not replace this version.
- **Android Emulator** and a system image if you will use an emulator. A physical
  Android device with USB debugging is another option. Use a Google APIs/Play image
  when testing optional Firebase push.

See [NDK installation](https://developer.android.com/studio/projects/install-ndk)
for selecting a specific side-by-side version. Add **Flutter 3.47.9's** `bin`
folder to the front of PATH, restart the terminal, then run:

```sh
flutter --version
flutter doctor -v
flutter doctor --android-licenses
```

Resolve Android toolchain/license errors before continuing. Package restoration
and the first Gradle build require access to pub.dev, Google's Android repositories
and Maven Central. The first build downloads a roughly 235 MB Gradle distribution
plus Android/Dart dependencies and can take considerably longer than later builds.
If the network requires a proxy, configure it for your own terminal/Gradle user
settings; no proxy or mirror belonging to the original author is supplied.
Never copy another computer's `local.properties` or Gradle cache.
A Windows-desktop/Visual Studio warning in `flutter doctor` does not prevent an
Android build. Node.js, React/Remotion, Python and PostgreSQL are not prerequisites
for running or exporting the Android app; they are used only by optional tooling.

### 2. Clone and open the Flutter project

```sh
git clone https://github.com/TrezzyCode/smart-campus-facility-management.git
cd smart-campus-facility-management/app
flutter pub get --enforce-lockfile
```

Alternatively use **Code → Download ZIP** on GitHub and extract the entire repository
first. Keep the top-level `scripts/`, `export_apk.bat` and `app/` folders together;
do not run from inside a ZIP. On Windows, prefer a short checkout path such as
`C:\src\UniServe`, outside cloud-synced folders and without non-ASCII characters,
to avoid Android toolchain path/length limitations. This is an example, not a required
installation path. A private repository requires access to the repository.

In Android Studio choose **Open** and select the **`app` folder**, containing
`pubspec.yaml`. Do not select only `app/android`. If prompted, select your own
Flutter **3.47.9** SDK under **Settings → Languages & Frameworks → Flutter**.
Keep the committed `pubspec.lock`; do not run `flutter upgrade` or `pub upgrade` as
a setup step. Dependency restoration generates `.dart_tool`; the first Flutter
build prepares the Gradle wrapper launchers and `android/local.properties` for
this computer. These generated files are intentionally not committed.

### 3. Configure your own backend

Create a Supabase project, enable Email/Password authentication and apply the SQL
files in `app/supabase/migrations/` in filename order, **001 through 033**. Existing
installations should apply only missing migrations, without rerunning their initial
setup. See [backend setup](app/docs/supabase_setup.md) for accounts and optional services.

Copy `app/config/app_config.example.json` to `app/config/app_config.local.json`.
Replace its placeholders with your own project's HTTPS URL and client publishable
key from your Supabase project's Connect/API settings. The JSON keys must remain
`SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`. On Windows PowerShell, from `app`:

```powershell
Copy-Item config/app_config.example.json config/app_config.local.json
```

Edit the copied file before running the configured app or the exporter. The template
is not a working backend, and no shared accounts or passwords are included. The
local file is ignored by Git. Never put service-role keys, private signing
keys or Firebase service-account credentials in the app.

### 4. Run the application

Select **Run → Edit Configurations → + → Flutter** (or the shared **UniServe**
configuration). With `app` opened as the project, select **`lib/main.dart`**
inside it as the Dart entrypoint; the project/working directory is the folder
containing `pubspec.yaml`. The committed `.run/UniServe.run.xml` uses
`$PROJECT_DIR$/lib/main.dart`, so it follows the location of your checkout.
Add the following **Additional run args**:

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
reload cannot add missing backend settings. For a UI-only preview before creating
a backend, select the shared **UniServe UI preview** configuration, or run
`flutter run` without the `--dart-define-from-file` argument. It launches without
backend settings, with sign-in disabled. The configured **UniServe** launch and
`export_apk.bat` require a populated local JSON file. A preview is not an offline
version of booking, attendance or chat.

### 5. Optional push notifications

Firebase is optional for basic app use. To enable Android system push, create your
own Firebase Android app using package ID `com.smartcampus.smart_campus_app`, download
its `google-services.json` and place it at `app/android/app/google-services.json`.
This file is intentionally not tracked. Without it, push registration is skipped
and other Supabase-backed features remain available.

Follow [push setup](app/docs/push_notifications_setup.md) to configure server-side
credentials and scheduled delivery. Core in-app notifications do not need Firebase.

## Local configuration checklist

| File or setting | Needed for | How it is supplied on a new computer |
| --- | --- | --- |
| `app/config/app_config.local.json` | Real sign-in and configured APK export | Copy the example, then enter your own Supabase URL and client publishable key. |
| `app/android/local.properties` | Android compilation | Generated by Flutter using this computer's SDK paths; never copy the author's file. |
| `app/android/app/google-services.json` | Optional system push | Download from your own Firebase Android app; basic compilation does not require it. |
| Supabase migrations and Auth users | Booking, attendance, chat and other real data | Apply 001–033 to your own project and create confirmed users with appropriate profile roles. |
| Edge Function secrets and Cron/Vault settings | Optional AI drafts and scheduled push | Configure on your own backend, following the linked setup guides. |
| Private release keystore/signing configuration | Store distribution or stable signing across PCs | Create and manage your own; local evaluation APKs currently use a generated debug key. |

## Build and check

From `app`:

```sh
flutter analyze
flutter test
flutter build apk --debug --dart-define-from-file=config/app_config.local.json
```

The APK is `app/build/app/outputs/flutter-apk/app-debug.apk` relative to the
repository root (or `build/app/outputs/flutter-apk/app-debug.apk` from `app`).
For a release build:

```sh
flutter build apk --release --dart-define-from-file=config/app_config.local.json
```

The release file is `app/build/app/outputs/flutter-apk/app-release.apk`. In Android
Studio, use **View → Tool Windows → Terminal**, confirm you are in `app`, and run
these commands so the backend compile-time arguments are included. Do not assume
that a separate generic Build APK action inherits a Flutter Run configuration.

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

```powershell
.\export_apk.bat -FlutterPath "D:\SDKs\flutter_3.47.9"
```

The chosen path is saved only in ignored `app/.local/export-settings.json`, so each
computer can have a different SDK location. `UNISERVE_FLUTTER_BAT` is another
explicit override. No developer-specific path is built into the exporter.

From a PowerShell terminal in the repository root, prefix the filename with
`.\`. In Command Prompt, the filename alone works. Useful PowerShell options:

```powershell
.\export_apk.bat -Check -NoPause
.\export_apk.bat -Mode debug -NoPause -NoOpen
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
| Dart SDK constraint or dependency resolution error | Check the Flutter/Dart versions; keep `pubspec.lock` and restore with `flutter pub get --enforce-lockfile`. |
| Android SDK or license error | Run `flutter doctor -v`; install Platform 36/build tools and accept licenses. |
| Gradle Java incompatibility | Check the Java path in `flutter doctor -v`. If necessary run `flutter config --jdk-dir="<your-own-JDK-folder>"`; also select that JDK for Gradle in Android Studio. |
| NDK not installed / missing source.properties | Install side-by-side NDK 28.2.13676358; let installation finish, then rebuild. |
| Wrong Flutter picked / AGP minimum version error | Check `where.exe flutter` and `flutter --version`; select 3.47.9 in both Android Studio and PATH, or pass `-FlutterPath` to the exporter. |
| No emulator/device | Start an AVD in Device Manager, or authorize USB debugging; verify with `flutter devices`. |
| Emulator requires hardware acceleration | Enable/configure supported emulator virtualization for your own computer, or use a physical Android device. This is separate from compiling an APK. |
| First build waits while downloading Gradle/Maven artifacts | Check network/proxy/firewall access and the local build log. The SDK and first Gradle distribution are not bundled with the repository. |
| Export window closes immediately | Use the updated BAT together with its matching `scripts/` folder; default double-click now pauses even if PowerShell cannot start the script. Open it from a terminal to see operating-system errors. |
| INSTALL_FAILED_UPDATE_INCOMPATIBLE | Another build with the same app ID was signed with a different development key. Use the same signing key or uninstall that test installation first (this removes its local data). |
| Missing database function | Apply all pending SQL migrations, including 033 for maintenance updates. |
| Report cannot be edited/deleted | Only its owner can modify a submitted report; assigned/in-progress/resolved reports are protected. |
| Authentication works but no notifications arrive | Distinguish in-app notices from optional FCM; verify your own Firebase/backend setup and device permission. |

## Verification

This source snapshot was checked with a clean project export: dependency restoration,
static analysis, **144 automated Flutter tests** and an Android Debug build without
backend configuration or Firebase settings. The Windows exporter has **11 preflight
and launcher checks**, including zero-argument launch, paths with spaces, missing
configuration and failure-window retention. A configured local Release export and
a clean-copy Release export with fixture client settings were also checked.

The clean copy has no previous project build outputs, `.dart_tool`, local SDK
settings or Firebase file. Compilation reuses installed SDKs and dependency/tool
caches; a completely cold-cache network download is not a completed test. A local PostgreSQL fixture also installs
all 33 migrations in order and passes 22 maintenance permission/function checks.
These checks do not replace testing on a second physical computer, a separately
configured backend and an Android device. See the checklist above for the local
settings that are intentionally absent from a GitHub download.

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
