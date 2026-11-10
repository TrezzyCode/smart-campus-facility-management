# UniServe Flutter Application

This folder contains **UniServe**, the campus facility and service management
mobile application.

The complete project overview, system objectives, role permissions, feature
status, APK export instructions and Student/Staff/Admin usage guide are
maintained in the repository root:

**[Read the complete UniServe guide](../README.md)**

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

The repository currently contains Supabase Migrations 1–17. Check
`docs/PROJECT_HANDOFF.md` for the last migration explicitly confirmed in the
cloud before applying pending files. See `docs/supabase_setup.md` for setup and
demo-account details.

Migration 13 adds topic-based private conversations and the first human-reviewed
AI support workflow. Migration 14 registers the versioned prompt and real model
configuration, and Migration 15 grants the Edge Function its minimum backend
permissions. When the function or model is unavailable, the workflow continues
safely with its Mock fallback.

Migration 16 adds a Staff-managed approved knowledge base so Gemini drafts are
grounded in system information and visibly flag unsupported answers.

Migration 17 prepares the free `gemini-3.5-flash-lite` replacement; the Edge
Function retries transient Gemini capacity/time-out failures before falling
back safely to the Mock draft.


