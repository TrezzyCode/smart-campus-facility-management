# Smart Campus Flutter Application

This folder contains the Flutter application for the **Smart Campus Facility &
Service Management System**.

The complete project overview, system objectives, role permissions, feature
status, APK export instructions and Student/Staff/Admin usage guide are
maintained in the repository root:

**[Read the complete Smart Campus guide](../README.md)**

## Quick run

Open this `app` folder in Android Studio and add the following to the Flutter
run configuration under **Additional run args**:

```text
--dart-define-from-file=config/app_config.local.json
```

Then select an Android emulator or connected phone and run `lib/main.dart`.

## Quick verification

```powershell
flutter analyze
flutter test
```

## APK export

Return to the repository root and double-click `export_apk.bat`. The generated
test APK is placed at:

```text
app\build\app\outputs\flutter-apk\app-release.apk
```

## Important backend requirement

The app expects a configured Supabase project with Migrations 1–10 applied in
filename order. See `docs/supabase_setup.md` for setup and demo-account details.

