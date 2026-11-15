# UniServe Android push notifications

## State and scope

The Android app is registered in Firebase project
`uniserve-campus-danielteh-2026` (Spark). `google-services.json` is the
public Android client configuration, not a server credential. Supabase remains
the source of in-app notifications and read state. FCM only delivers chat,
announcement and booking-reminder system notifications to registered devices.
The booking reminder is generated when a confirmed booking starts within 30
minutes; the worker runs once per minute. Android permission is requested
after sign-in. iOS is not configured.

As of 15 November 2026, Migration 020 is confirmed applied and the
`send-notifications` Edge Function is ACTIVE at version 1 with Verify JWT off.
Server secrets, Cron and end-to-end device delivery remain unverified.

## Required cloud setup

1. **Done:** Migration 020 was applied in Supabase SQL Editor after retaining
   the existing `ai_review` notification kind. Do not re-run it. The migration
   does not schedule or send pushes by itself.
2. In Firebase Console > Project settings > Service accounts, create a private
   service-account key with FCM send permission. Never commit that JSON or
   paste it into chat. Store its full JSON as the Supabase Edge Function secret
   `FIREBASE_SERVICE_ACCOUNT_JSON`.
3. Generate an independent, long random value. Store it as the Edge Function
   secret `PUSH_CRON_SECRET` and in Supabase Vault under the name
   `uniserve_push_cron_secret`. Keep it out of source and chat.
4. **Done:** `supabase/functions/send-notifications/index.ts` is deployed as
   `send-notifications`, with **Verify JWT off**. The function rejects requests
   without the `x-cron-secret` header and uses Supabase's injected service
   secret only on the server.
5. Enable Supabase Cron and `pg_net`, then schedule a POST every minute to
   `/functions/v1/send-notifications`. The following SQL is a template for the
   Supabase SQL Editor for this project's public URL. The Vault secret from
   step 3 must already exist. Do not substitute a publishable or service-role
   key into this SQL.

```sql
select cron.schedule(
  'uniserve-send-notifications',
  '* * * * *',
  $$
  select net.http_post(
    url := 'https://YOUR_PROJECT_REF.supabase.co/functions/v1/send-notifications',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', (
        select decrypted_secret from vault.decrypted_secrets
        where name = 'uniserve_push_cron_secret'
      )
    ),
    body := '{}'::jsonb
  );
  $$
);
```

## Verify on Android

Build and install the app again after `google-services.json` is present. Sign
in on a Google Play-enabled device, allow notifications, and verify that the
device ID appears in `push_device_tokens` for that profile. Send a new private
chat message and a published announcement while the recipient app is in the
background. For booking, create a confirmed booking 30–35 minutes ahead and
wait for the next minute tick; check both `in_app_notifications` and the system
notification. A foreground app uses the existing in-app banner. Sign out and
verify the device registration is removed. Do not print or share device IDs.

## Limits

This is best-effort push; FCM delivery and network access are not guaranteed
at an exact minute. The in-app record survives delivery failure. If a booking
is cancelled before the worker sends it, its reminder is removed. Pending
delivery retries up to five times with backoff. The worker processes up to 25
notifications per minute, so a large broadcast may take several minutes.
