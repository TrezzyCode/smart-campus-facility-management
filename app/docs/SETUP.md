# Detailed Android Studio setup

All project paths below are relative to the repository or the opened `app` folder.
Use SDK locations belonging to your own computer.

## Windows setup assistant

On Windows 10/11 x64, extract the **whole repository ZIP**, then double-click
**START_HERE.bat** in the repository root. Keep `scripts` and `app` beside it.
No author-specific installation folder is required.

1. Press Enter for a UI preview, or type **I** and choose a client configuration
   JSON supplied by your project maintainer. Preview cannot sign in to Supabase.
2. Review and accept the Android Studio/Android SDK license prompts when shown.
   Allow time for several gigabytes of official tools and first-build dependencies.
3. The assistant installs missing tools, restores locked packages, builds a Debug
   APK, then opens the `app` project in Android Studio. Select **UniServe Ready**,
   choose an Android device and press **Run**.

### Reuse existing tools and downloads

The assistant checks installed compatible tools before downloading. It also looks
for Flutter SDKs extracted under common development folders or **Downloads**, and
checks both the normal Downloads folder and a Windows-redirected Downloads folder
for matching installer ZIPs. An archive must match the official expected checksum.
It is not a full-drive scan; custom SDK locations can be supplied with
`-FlutterPath`, `-StudioPath` or `-AndroidSdkPath`.

To transfer installers from another PC, copy completed ZIPs into a **tool-cache**
folder beside `START_HERE.bat`. You may also use
`START_HERE.bat -DownloadCache "<your-cache-folder>"`. The helper accepts its own
cache filenames or original vendor ZIP filenames and validates each before use.
`tool-cache` is ignored by Git. For example, the fixed Flutter SDK archive can be
named `flutter-3.47.9.zip` or `flutter_windows_3.47.9-stable.zip`. The helper's
managed archives are normally under `%LOCALAPPDATA%/UniServe/dev/downloads`;
`app/.local/setup/state.json` records a custom tool directory.

Interrupted downloads keep their `.part` files and resume on rerun when the server
supports HTTP ranges. Slow transfers are allowed: only a transfer below one byte
per second for three minutes reconnects, with up to four attempts. A continuing
20–100 KiB/s download is not rejected for being slow. Temporary server failures
retain saved bytes. A server that
cannot resume may require a fresh transfer. Changed archive versions or failed
hashes are not reused. Checksums remain mandatory and HTTPS validation is enabled.
This reduces repeated downloads; it cannot guarantee a faster internet route.
Do not run two setup instances against the same tool folder simultaneously.

### Connect another computer to the existing backend

Copy `app/config/app_config.local.json` from the working computer separately from
GitHub, using a private transfer. This project-specific JSON contains the existing
Project URL and client Publishable key; it is not a Firebase service account or
a database password. Import it by typing **I** in the assistant's initial prompt,
or place it directly at `app/config/app_config.local.json` before launching the
assistant. Do not press Enter for preview when you want real sign-in.

After Flutter is available, configured setup automatically makes a read-only
Supabase Auth connection check. Look for **Supabase project connection succeeded.**
An unreachable project or rejected key stops setup before it claims readiness.
This verifies network access and key acceptance, not a user's email/password.
Use an existing active account on that same project after launching the Android
app. No new Supabase project, SQL reinstall or backend running on the original
computer is required. Firebase configuration is separate and optional for push.

The first build can also install additional SDK platforms/CMake required by
individual plugins after you accept their licenses.

It uses official, checksum-verified Git, Android Studio, Flutter and Android
command-line-tool archives. It checks that Java actually launches, supports both
`jbr` and older `jre` IDE layouts, and installs a separate Java runtime if needed.
WinGet is not required. Tools and a separate IDE profile are stored under your
Windows user account; the helper generates this computer's SDK paths and project
settings. It does not publish or create backend credentials.

If preparation fails, the window keeps the error visible. Correct the reported
issue and rerun; completed downloads are reused. Logs are in
`app/.local/setup/`. The generated `state.json` records selected local tool paths.
Running `START_HERE.bat -Check` performs a read-only preflight. For a repeatable
isolated tool/profile/cache installation, use `START_HERE.bat -Isolated`.

The assistant does not silently accept licenses, enable hardware virtualization,
create Supabase accounts, or authorize a phone. A physical phone still needs USB
debugging permission. Alternatively, `START_HERE.bat -WithEmulator` prepares an
emulator when supported hardware acceleration is available. Internet access and
sufficient disk space remain necessary; downloads can be blocked by a proxy or
firewall.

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
setup. See [backend setup](supabase_setup.md) for accounts and optional services.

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

Follow [push setup](push_notifications_setup.md) to configure server-side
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
