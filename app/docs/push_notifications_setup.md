# Optional Android push notifications

Core Supabase functionality works without Firebase configuration. System push
notifications require your own Firebase Android project and a configured backend.

1. Register Android package `com.smartcampus.smart_campus_app` in Firebase.
2. Download your project's `google-services.json` to `android/app/google-services.json`.
   This generated client configuration is ignored by Git. Rebuild the app afterward.
3. Enable the Firebase Cloud Messaging HTTPv1 service for your Firebase project.
4. Store a Firebase service-account JSON as Supabase Edge Function secret
   `FIREBASE_SERVICE_ACCOUNT_JSON`. Keep the private file outside the repository.
5. Generate a random authentication string and save the same value as Edge secret
   `PUSH_CRON_SECRET` and Vault secret `uniserve_push_cron_secret`. Do not put its
   value in a source file or a public SQL example.
6. Deploy `supabase/functions/send-notifications` to your project. This endpoint
   authenticates its scheduled requests with the Cron secret header.
7. In `supabase/cron/schedule_send_notifications.sql`, replace `YOUR_PROJECT_REF`
   with your own project reference before running it in SQL Editor. Enable the
   required `pg_cron` and `pg_net` extensions in your project.
8. Sign in on an Android device, allow notification permission and verify device
   registration and the delivery queue in your own Supabase Dashboard.

Reminders are queued before a confirmed room booking starts. Cancelling a booking
removes its queued reminder; a push already handed to FCM cannot be recalled.
Permission, network, token expiry and Android battery restrictions can affect
arrival. Keep notification text appropriate for an operating-system lock screen.
