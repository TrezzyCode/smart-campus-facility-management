# Supabase Setup — Phase 1

No paid plan or billing account is required for this setup.

## 1. Create the cloud project

1. Sign in to Supabase and create a Free project.
2. Choose the nearest available region to the demonstration location.
3. Generate and save a strong database password in a password manager.
4. Do not place the database password in this repository.

## 2. Apply the first migration

Use the Supabase SQL Editor to run:

`supabase/migrations/202611080001_auth_profiles.sql`

The migration creates profiles, roles, audit logs, user creation trigger, Row Level Security and the protected admin access function.

After the authentication migration succeeds, run:

`supabase/migrations/202611080002_facilities_attendance_booking.sql`

This second migration creates the shared Block A–C room catalogue, conflict-safe room bookings, cross-device attendance sessions and attendance records. It is required before testing Booking or Attendance on multiple devices.

Then run:

`supabase/migrations/202611080003_schedule_attendance_profile.sql`

Migration 3 adds the Monday–Sunday class schedule, links attendance sessions to the same room catalogue, and creates the avatar storage bucket and policies. Run it before testing Schedule, the new attendance setup, or profile photos.

Finally, run `supabase/migrations/202611080004_booking_local_time.sql`. It stores booking input as campus-local date plus 24-hour `HH:mm`, preventing the device timezone from moving an otherwise valid 8:00 AM–8:00 PM booking outside opening hours.

Run `supabase/migrations/202611080005_attendance_announcements.sql` last. It fixes attendance check-in error `42702` and adds staff announcements, student unread receipts, and the homepage announcement pop-up.

Then run `supabase/migrations/202611080006_booking_availability_local.sql`. It makes Room Status use the same Malaysia campus time as booking creation and returns each room's booked intervals for the selected day.

Finally, run `supabase/migrations/202611090007_announcement_management_realtime.sql`. It adds staff edit/delete controls and enables realtime announcement changes across signed-in devices.

Run `supabase/migrations/202611090008_course_enrollment_attendance_maintenance.sql` after Migration 7. It adds class enrolment, student-only schedules, one attendance record per class/day, Attendance Today, and maintenance requests with photo storage.

Run `supabase/migrations/202611090009_messaging_and_attendance_windows.sql` after Migration 8. It adds the student community, Student–Staff private messaging with CRUD and realtime updates, admin moderation, and server-enforced attendance time windows.

Run `supabase/migrations/202611090010_notifications_and_chat_moderation.sql` after Migration 9. It adds persistent in-app announcement/chat notifications, unread counters, realtime notification delivery, and Admin edit/delete moderation for Student Community messages. Do not remove or replace the earlier migrations.

Run `supabase/migrations/202611090011_schedule_management_chat_attachments.sql` after Migration 10. It adds schedule teacher details, staff-owned schedule edit/delete, schedule-only attendance generation, and private chat attachment storage. Keep the `chat-attachments` bucket private; the migration installs participant-only access policies.

Run `supabase/migrations/202611090012_community_notifications_reports.sql` after Migration 11. It lets Admin publish and moderate Student Community content, makes notification badges clear when items are opened or dismissed, and adds student edit/delete support for submitted maintenance reports. Earlier migrations must remain in place.

Run `supabase/migrations/202611090013_ai_assisted_support_foundation.sql` after Migration 12. It adds topic-based Student–Staff conversation lifecycle, private AI jobs and drafts, a mock AI generator, the Staff review queue, atomic approve/edit/reject RPCs, and audit records. Do not add a Gemini key yet; this phase intentionally uses the mock provider to verify that unapproved drafts remain invisible to students.

Run `supabase/migrations/202611090014_ai_model_and_prompt_registry.sql` after Migration 13. It registers the free-tier Gemini model, stores the versioned UniServe support prompt and structured output schema, and selects the real model for the `student_reply_draft` workflow. The Mock generator remains active as a safe fallback.

## 3. Bootstrap the first admin

1. Create the first account through Supabase Authentication or the app after Auth UI is connected.
2. In the SQL Editor, run the following once with the real account email:

```sql
update public.profiles
set role = 'admin'
where email = lower('admin.demo@smartcampus.test');
```

After the first admin exists, role changes must use the protected `admin_set_user_access` function rather than direct client updates.

## 4. Configure a local Flutter run

Copy `config/app_config.example.json` to the ignored file:

`config/app_config.local.json`

Fill it with the Project URL and Publishable Key from the Supabase Connect panel. Never use a secret or service-role key in the mobile app.

Run:

```powershell
flutter run --dart-define-from-file=config/app_config.local.json
```

For Android Studio, open **Run > Edit Configurations** and add this to
**Additional run args** for the Flutter `main.dart` configuration:

```text
--dart-define-from-file=config/app_config.local.json
```

Verify the saved URL and publishable key without printing either value:

```powershell
dart run tools/verify_supabase_connection.dart
```

Without this file, the app still opens, but secure Student and Staff sign-in remains disabled and the login page explains that Supabase is not configured.

## 5. Required verification

- A newly created Auth user receives a matching `profiles` row.
- The new account defaults to `student`, even if client metadata attempts to request another role.
- A student can select and update only their own permitted profile fields.
- A student cannot read another profile or audit logs.
- Only an admin can call `admin_set_user_access` successfully.
- Secret keys and the database password do not appear in Git status.

## 6. Demo accounts

After creating the three Auth users from the Dashboard with **Auto Confirm User** enabled, run `supabase/seed.sql` in the SQL Editor. The script contains no passwords. It verifies that all profiles exist before assigning the student, staff and admin demo roles.

## 7. Password recovery email

Add `smartcampus://reset-password` under **Authentication > URL Configuration > Redirect URLs**. The Android app is registered to open this link and shows the new-password screen.

The reset email uses the Android app link, not a web reset page. Open a fresh reset email on the Android device with UniServe installed. The app verifies the link before showing the new-password fields; expired links show an error and require a new email. Keep the Reset password email template pointed at `{{ .ConfirmationURL }}`.

The demo addresses ending in `.test` are intentionally non-deliverable and cannot receive recovery mail. Supabase's built-in mail service also sends only to organization Team member addresses and is limited to two emails per hour. To test without custom SMTP, create an Auth account using a real email that is also a project Team member. For delivery to normal users, configure a custom SMTP provider.

## 8. AI-assisted support

1. Apply Migration 14, Migration 15, Migration 16 and Migration 17 after
   Migration 13, always in filename order. Check `PROJECT_HANDOFF.md` before
   running a migration to distinguish confirmed cloud state from pending work.
2. Create a Gemini API key in Google AI Studio. Use a free-tier project for the FYP prototype and never paste the key into Flutter, this repository, or a database table.
3. In Supabase Dashboard, open **Edge Functions > Secrets** and add:

```text
GEMINI_API_KEY=your key from Google AI Studio
```

4. Deploy `supabase/functions/generate-ai-draft/index.ts` as an Edge Function named exactly `generate-ai-draft`. Disable the Dashboard's legacy **Verify JWT** switch; the handler validates the signed-in Student JWT itself.
5. Restart the app, send a plain-text Student-to-Staff private message, then open the Staff AI review queue. A successful real draft is labelled `google · gemini-3.1-flash-lite`; a configuration, network, quota, or model failure safely remains `mock · mock-support-v1`.

6. After Migration 16, deploy the latest function code again. Staff/Admin can then manage grounded campus information under **AI review queue > Knowledge**. New drafts display confidence, approved-source count and any risk flags.

7. Migration 17 selects `gemini-3.5-flash-lite`. The matching function version
   retries transient Gemini `429`, `5xx` and timeout failures before keeping the
   Mock fallback.

Migration 15 grants the hosted backend role only the table operations required by this function. The function authenticates the Student, verifies ownership of the source message, sends only the current conversation summary and latest twelve messages, removes common email/IP/phone/identifier patterns, validates structured JSON, and updates the private draft. It cannot send a reply to the Student; Staff approval remains mandatory.

