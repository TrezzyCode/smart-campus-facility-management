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

## One-click start on Windows

1. Download **Code → Download ZIP** and extract the entire repository to a short
   folder such as `C:\src\UniServe`.
2. Double-click **`START_HERE.bat`**. Press **Enter** for a UI preview, or **I** to
   select your own backend configuration JSON.
3. Wait for **Debug build passed**. Android Studio opens the `app` project with
   **UniServe Ready** selected. Choose your Android device and press **Run**.

The script finds or installs Git, Android Studio, **Flutter 3.47.9**, Android SDK
Platform 36, Build-Tools 36.0.0 and NDK 28.2.13676358. It prepares the Dart/Flutter
plugins, project SDK paths and run configuration, restores locked dependencies,
and verifies a Debug build before opening the IDE. Run it again to reuse completed
steps after a network interruption.

**First run:** allow installer/UAC prompts and review Android SDK licenses when
asked; the first IDE launch can also ask to trust the project. Use Windows 10/11 **x64**, Windows App Installer (WinGet), an internet
connection and roughly **20 GB free disk space**. If WinGet is missing, install
[App Installer](https://aka.ms/getwinget) and run the script again. Downloads can
be several GB; this is not an instant or fully unattended installation.

**Device:** a phone needs USB debugging and on-device authorization. To prepare
an emulator instead, open a terminal in the repository root and run:

```powershell
.\START_HERE.bat -WithEmulator
```

Emulators also require supported hardware virtualization; the script cannot enable
BIOS settings. No connected device is required to complete the Debug build.

**Backend:** preview works without any configuration and has sign-in disabled.
To use login, chat, booking and attendance, import a valid client JSON for an
already configured Supabase project. The script does not create a cloud backend,
users or database tables. See [backend setup](app/docs/supabase_setup.md).
Firebase remains optional. No personal backend settings are included in GitHub.

Setup state/logs and generated IDE files stay local and are ignored by Git.
Tools default to `%LOCALAPPDATA%\UniServe\dev` (or `%SystemDrive%\UniServeTools`
when the profile path contains spaces/non-ASCII characters). Android packages use
the detected SDK folder. The script supplies the correct PATH to the IDE it launches and uses
a separate **UniServe IDE profile**, leaving ordinary IDE preferences separate.
It sets Flutter's **user-level Android SDK/JDK/Studio locations**; an existing
`.flutter_settings` file is backed up under `app/.local/setup/` first. Reopen the
prepared project through `START_HERE.bat` to keep its SDK environment.

Optional commands:

```powershell
# Check tools without downloading, installing or writing configuration.
.\START_HERE.bat -Check
# Import your own client settings, or force a backend-free preview.
.\START_HERE.bat -ConfigPath "D:\my-private-config\app_config.local.json"
.\START_HERE.bat -Preview
# Override nonstandard installations when necessary.
.\START_HERE.bat -FlutterPath "D:\SDKs\flutter" -StudioPath "D:\Android Studio" -ToolsRoot "D:\UniServeTools"
```

<details>
<summary>Manual installation, configuration and troubleshooting reference</summary>

## Manual Android Studio setup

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
first. Keep the complete repository layout and do not run from inside a ZIP. On Windows, prefer a short checkout path such as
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

Edit the copied file before running the configured app or building a configured APK. The template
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
the configured APK build commands require a populated local JSON file. A preview is not an offline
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

## Troubleshooting

| Symptom | Check |
| --- | --- |
| Sign-in disabled / backend not configured | Open `app`, create the local JSON and use the run arguments above; fully restart. |
| Dart SDK constraint or dependency resolution error | Check the Flutter/Dart versions; keep `pubspec.lock` and restore with `flutter pub get --enforce-lockfile`. |
| Android SDK or license error | Run `flutter doctor -v`; install Platform 36/build tools and accept licenses. |
| Gradle Java incompatibility | Check the Java path in `flutter doctor -v`. If necessary run `flutter config --jdk-dir="<your-own-JDK-folder>"`; also select that JDK for Gradle in Android Studio. |
| NDK not installed / missing source.properties | Install side-by-side NDK 28.2.13676358; let installation finish, then rebuild. |
| Wrong Flutter picked / AGP minimum version error | Check `where.exe flutter` and `flutter --version`; select 3.47.9 in both Android Studio and PATH. |
| No emulator/device | Start an AVD in Device Manager, or authorize USB debugging; verify with `flutter devices`. |
| Emulator requires hardware acceleration | Enable/configure supported emulator virtualization for your own computer, or use a physical Android device. This is separate from compiling an APK. |
| First build waits while downloading Gradle/Maven artifacts | Check network/proxy/firewall access and the local build log. The SDK and first Gradle distribution are not bundled with the repository. |
| INSTALL_FAILED_UPDATE_INCOMPATIBLE | Another build with the same app ID was signed with a different development key. Use the same signing key or uninstall that test installation first (this removes its local data). |
| Missing database function | Apply all pending SQL migrations, including 033 for maintenance updates. |
| Report cannot be edited/deleted | Only its owner can modify a submitted report; assigned/in-progress/resolved reports are protected. |
| Authentication works but no notifications arrive | Distinguish in-app notices from optional FCM; verify your own Firebase/backend setup and device permission. |

</details>

## Verification

The Windows setup helper passes **30 offline regression checks**, including missing
tools/packages, pinned versions, preview/config import, IDE preparation, invalid
downloads and command failures. A real clean-project setup also completed its
Debug build using existing installed tools and packages. A blank physical Windows
computer, first-time WinGet installations and full cold-cache downloads have not
been tested end to end.

This source snapshot was checked with a clean project export: dependency restoration,
static analysis, **144 automated Flutter tests** and an Android Debug build without
backend configuration or Firebase settings. Release APK builds were also checked
using local client settings and fixture client settings in a clean source copy.

The clean copy has no previous project build outputs, `.dart_tool`, local SDK
settings or Firebase file. Compilation reuses installed SDKs and dependency/tool
caches; a completely cold-cache network download is not a completed test. A local PostgreSQL fixture also installs
all 33 migrations in order and passes 22 maintenance permission/function checks.
These checks do not replace testing on a second physical computer, a separately
configured backend and an Android device. See the checklist above for the local
settings that are intentionally absent from a GitHub download.

## Repository layout

```text
START_HERE.bat              Windows one-click preparation and IDE launch
scripts/windows_setup*.ps1  Public setup helpers (no backend credentials)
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
