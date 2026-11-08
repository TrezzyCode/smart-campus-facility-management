# Smart Campus App

Flutter mobile app starter for the Smart Campus Facility and Service Management System.

## Current starter

- Flutter Material 3 app shell, shared theme, responsive home screen.
- Six module entry points with starter notes; each can be expanded independently.
- Android and web targets. Chrome gives a quick preview; Android Studio or a connected phone can run the Android build.
- No authentication, backend, database, push service, QR scanner, or chat transport is connected yet. Those are future implementation steps, not working features in this starter.

## Run in Chrome

From this `app` folder, run in PowerShell:

```powershell
$flutter = 'C:\Users\danie\develop\flutter_windows_3.47.9-stable\flutter\bin\flutter.bat'
& $flutter run -d chrome
```

## Run on Android

Finish Android Studio's SDK setup first, then connect a phone with USB debugging or create an Android emulator. In PowerShell:

```powershell
$flutter = 'C:\Users\danie\develop\flutter_windows_3.47.9-stable\flutter\bin\flutter.bat'
& $flutter devices
& $flutter run
```

## Where to add ideas

- `lib/core/models/app_module.dart`: update module descriptions and the first-step notes.
- `lib/features/dashboard/`: home screen and module cards.
- `lib/features/<module_name>/`: add each module's own presentation, data, and domain code as it grows.
- `lib/core/`: shared theme, navigation, validation, and reusable services.

Keep module decisions aligned with the report. The final project objective lists six functional modules. Reporting & Analytics Dashboard appeared in an earlier list and should be added only if the team or tutor confirms it is in scope.

## Suggested implementation order

1. Agree each module's CRUD fields and ownership rules with the team.
2. Build the local screens and input validation for each module.
3. Agree a shared data model and backend before connecting modules.
4. Add role enforcement, status notifications, QR facility-use attendance, and both chat flows.
5. Integrate modules and update the report as the design changes.

