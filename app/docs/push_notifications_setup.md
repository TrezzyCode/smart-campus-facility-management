# UniServe Android push notifications

## State and scope

The Android app is registered in Firebase project
`uniserve-campus-danielteh-2026` (Spark). `google-services.json` is the
public Android client configuration, not a server credential. Supabase remains
the source of in-app notifications and read state. FCM only delivers chat,
announcement and booking-reminder system notifications to registered devices.
The booking reminder is generated when a confirmed booking starts within 30
minutes; the worker runs once per minute. Android permission is requested
after sign-in. iOS is not configured. As of 16 November, chat and announcement
system notifications use the stored sender/title and a short message preview.
Android may show that preview on the lock screen depending on the user's
notification privacy settings. Foreground messages also create a system
notification via the Android bridge; the in-app top card remains immediate.
Sign-out clears the app's system notifications so a later account cannot see
the previous account's message previews.

As of 15 November 2026, Migration 020 is confirmed applied and the
`send-notifications` Edge Function is ACTIVE at version 7 with Verify JWT off.
The `FIREBASE_SERVICE_ACCOUNT_JSON` and `PUSH_CRON_SECRET` Edge Secrets are
confirmed present by name, without inspecting their contents. The user
reported saving the same cron secret in Vault and the corrected SQL returned
`schedule 1`, creating minute job ID 1. Read-only checks then showed Vault
was empty and scheduled HTTP calls returned 401. The user saved the named
Vault secret; the next scheduled call returned HTTP 200 at 15:03 UTC on
15 November 2026. Cron-to-function authentication is verified.
A configured Android debug APK built successfully. CPH2529 disconnected before
the first install attempt; after reconnect, `flutter install` unexpectedly
installed a stale release APK by uninstalling the old version. The intended
debug APK was then installed explicitly with `adb install -r` and launched.
The uninstall cleared local login state. The user signed in again and allowed
notifications. One device registration was confirmed. Disposable announcement,
direct-message-kind and booking-reminder notifications were each delivered to
the Android system tray on CPH2529. Their push queues recorded one attempt,
successful delivery and no error. The test records and temporary booking were
deleted. The chat test used a synthetic direct-message notification rather than
sending a real chat message through the app. The real chat trigger and sign-out
device unregister flow still need a device check.

## Required cloud setup

1. **Done:** Migration 020 was applied in Supabase SQL Editor after retaining
   the existing `ai_review` notification kind. Do not re-run it. The migration
   does not schedule or send pushes by itself.
2. **Done by the user:** In Firebase Console > Project settings > Service accounts, create a private
   service-account key with FCM send permission. Never commit that JSON or
   paste it into chat. Store its full JSON as the Supabase Edge Function secret
   `FIREBASE_SERVICE_ACCOUNT_JSON`. Its contents have not been validated.
3. Generate an independent, long random value once (for example, a 48-byte
   cryptographic random value encoded as Base64). This is a value you create,
   not one supplied by Firebase. Store exactly the same value as the Edge Function
   secret `PUSH_CRON_SECRET` and in Supabase Vault under the name
   `uniserve_push_cron_secret`. Keep it out of source and chat.
4. **Done:** `supabase/functions/send-notifications/index.ts` is deployed as
   `send-notifications`, with **Verify JWT off**. The function rejects requests
   without the `x-cron-secret` header and uses Supabase's injected service
   secret only on the server.
5. **Done by the user:** Run the entire
   `supabase/cron/schedule_send_notifications.sql` file **once** in SQL Editor.
   It enables `pg_cron` and `pg_net`, schedules a POST every minute and reads
   the cron secret from Vault. The
   Vault secret from step 3 must already exist. Do not substitute a publishable
   or service-role key into this SQL.

## Verify on Android

Build and install the app again after `google-services.json` is present. Sign
in on a Google Play-enabled device, allow notifications, and verify that the
device ID appears in `push_device_tokens` for that profile. Send a new private
chat message and a published announcement while the recipient app is in the
background. For booking, create a confirmed booking 30–35 minutes ahead and
wait for the next minute tick; check both `in_app_notifications` and the system
notification. A foreground app shows the new floating in-app card immediately
and creates a system notification when FCM arrives. Sign out and
verify the device registration is removed. Do not print or share device IDs.

## Limits

This is best-effort push; FCM delivery and network access are not guaranteed
at an exact minute. The in-app record survives delivery failure. If a booking
is cancelled before the worker sends it, its reminder is removed. Pending
delivery retries up to five times with backoff. The worker processes up to 25
notifications per minute, so a large broadcast may take several minutes.
