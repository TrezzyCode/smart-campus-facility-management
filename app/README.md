# UniServe Flutter application

Open this folder in Android Studio as the Flutter project.

See the [repository README](../README.md) for prerequisites, backend setup,
Android Studio run configuration, optional Firebase push, troubleshooting and APK builds.

```sh
flutter pub get --enforce-lockfile
flutter run --dart-define-from-file=config/app_config.local.json
```

Create `config/app_config.local.json` from the committed example using your own
Supabase project. No credentials or machine-local settings are included.
