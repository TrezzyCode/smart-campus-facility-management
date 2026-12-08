# UniServe — Campus Facility & Service Management

A Flutter mobile application that brings campus room booking, maintenance,
scheduling, attendance, announcements and communication into one system for
students, staff and administrators.

> Current status: functional FYP prototype connected to Supabase. The Android
> APK is suitable for demonstration and user testing, but is not yet a
> production or Play Store release.

## Product film

[![UniServe product film — booking, classes, attendance and campus conversations](app/promo/media/uniserve-product.gif)](app/promo/media/uniserve-product-silent.mp4)

**56 seconds · 1080p · silent.** The looping GIF previews the complete film;
[watch or download the full-quality MP4](app/promo/media/uniserve-product-silent.mp4).
Actual Flutter screens are composed with offline fictional demonstration data.

[Video source and editing guide](app/promo/ink-paper-20261205/) ·
[Independent film review](app/promo/ink-paper-20261205/verification/independent-review.md) ·
[Current project handoff](app/docs/PROJECT_HANDOFF.md)

## Project objective

The project replaces separate forms, messages and manual campus service
processes with one role-aware application. It gives users clear service status,
prevents booking conflicts, links classes to attendance, and keeps campus
communication in a shared database.

The project also demonstrates system planning, UI/UX design, Flutter
development, database design, validation, testing and collaborative integration
skills developed throughout the Diploma programme.

## Implemented system functions

| Module | Current implementation |
| --- | --- |
| User & Role Management | Supabase email/password authentication, Student/Staff portals, protected Admin role, persistent session, password recovery/change, editable full name and profile avatar. |
| Facility / Room Booking | Block A–C room directory, room availability by date/time, 8:00 AM–8:00 PM opening hours, one- or two-hour bookings, conflict prevention, owner cancellation before the start time and retained My Bookings history. |
| Maintenance Request | Students submit a location, description and optional photo; staff view requests and update their status from Submitted to Assigned, In Progress or Resolved. |
| Notification & Scheduling | Weekly Monday–Sunday class schedule, staff class creation, room/time selection, student enrolment, realtime campus announcements, in-app notification banners and persistent unread counters. |
| Attendance | Persistent unique QR/six-digit class codes, enrolled-student check-in, owner-only daily rosters with attended/absent/pending state and reported IP/device details, audited attendance corrections, duplicate and timing guards. |
| Messaging / In-App Chat | Student-only community, Admin edit/delete moderation, topic-based Student–Staff private chat, unread badges, live typing indicators, realtime updates, message CRUD, and a Staff-approved AI reply workflow. |

The Ink & Paper interface, Light / Dark / UniServe appearance choices, current metallic
logo, animated startup and responsive layouts support these six modules.

## Roles and access

### Student

- Sign in through the Student portal.
- View announcements and their personal weekly schedule.
- Check room availability, make a booking, cancel a future booking and review My Bookings.
- Submit maintenance reports with an optional image.
- Check in to an enrolled class using QR or a six-digit code.
- Join the Student Community and privately message a staff account.
- Update their name, avatar and password.

### Staff

- Sign in through the Staff portal.
- Create classes, choose a room and time, and enrol selected students.
- Generate and restore attendance codes only for their own scheduled class.
- Review their class roster, reported IP/device and attendance status; make audited corrections.
- View and update maintenance request status.
- Publish, edit and delete announcements for all users.
- Select a student account for private messaging.
- Update their profile and password.

### Admin

- Uses the Staff portal with the protected `admin` database role.
- Publishes, edits and deletes announcements.
- Views and moderates the Student Community.
- Is intentionally excluded from Student–Staff private conversations.

Authorization is enforced by PostgreSQL functions and Row Level Security, not
only by hiding Flutter buttons.

## Important business rules

### Booking

- Campus rooms are grouped into Block A, Block B and Block C.
- Booking hours are 8:00 AM–8:00 PM in Malaysia time.
- Each booking is limited to one or two hours.
- The booking must start in the future.
- Overlapping confirmed bookings for the same room are rejected by the server.
- Owners can cancel only before the server-side start time through **My bookings → Cancel**; the slot is released, pending reminders are removed, and cancelled history is retained.
- Room Status uses the selected date, time and duration.

### Schedule and attendance

- Staff must create a class and enrol students before attendance can be used.
- A staff member may generate a code from three hours before class until the class ends.
- A student may check in only while the scheduled class is in progress.
- Students see only enrolled classes; Staff/Admin see and manage only classes they created.
- Unrelated Staff/Admin cannot inspect another teacher's roster or IP records.
- Same-room overlaps and same-student timetable overlaps are rejected under concurrent writes.
- Active codes are restored after reopening; staff can explicitly replace or end a code.
- Original check-in time/IP are retained when the owner corrects an attendance status.
- The same student cannot check in twice for the same class on the same day.
- Timing is checked by Supabase using `Asia/Kuala_Lumpur`; changing the phone clock cannot bypass it.

### Messaging

- The Student Community is visible only to Student and Admin accounts.
- Students can edit or delete their own community messages.
- Admin can edit or delete any community message but cannot privately message students.
- Private conversations are restricted to Student ↔ Staff participants.
- A Student–Staff pair can resolve a topic and start a separate conversation without mixing AI context from an older issue.
- AI-assisted replies remain private drafts until the assigned Staff member approves or edits them; rejected drafts are never sent.
- Realtime updates synchronize message edits, deletions, typing status and unread notifications across devices.

AI support includes a real Gemini integration and a deterministic Mock fallback.
Replies remain private Staff-reviewed drafts. Deployment/version details and known
verification limits are recorded in the [handoff](app/docs/PROJECT_HANDOFF.md).

## Technology stack

| Layer | Technology |
| --- | --- |
| Mobile app | Flutter 3.47.9 and Dart |
| UI state | Riverpod |
| Backend | Supabase Free |
| Database | PostgreSQL |
| Authentication | Supabase Auth |
| Authorization | Row Level Security and protected RPC functions |
| File storage | Supabase Storage |
| Realtime | Supabase Realtime |
| QR scanning / generation | `mobile_scanner` and `qr_flutter` |
| Local settings | `shared_preferences` |

No paid database or locally running server is required. Supabase is
cloud-hosted, so closing the Supabase Dashboard browser tab does not stop the
application backend.

## Project structure

```text
export_apk.bat                 One-click Android APK export
app/
  assets/                      Logo and app assets
  config/                      Local Supabase build configuration
  docs/                        Architecture, database and setup notes
  lib/core/                    Theme, backend configuration and shared widgets
  lib/features/authentication Authentication and profile logic
  lib/features/campus/         Booking, attendance, schedule, chat and services
  supabase/migrations/         Database migrations 001–032
  supabase/functions/          AI draft generation and queued push delivery
  test/                        Flutter unit tests
```

## Supabase setup

1. Create a Supabase Free project.
2. Run every SQL file under `app/supabase/migrations/` in filename order,
   starting with Migration 001 and ending with Migration 032. Check the handoff
   before applying migrations to an existing deployment. Do not delete or
   replace earlier migrations.
3. Copy `app/config/app_config.example.json` to
   `app/config/app_config.local.json`.
4. Put the project URL and Supabase publishable key in the local configuration.
5. Never use a `service_role` key inside the mobile application.
6. Create the Auth users and assign their demo roles as described in
   `app/docs/supabase_setup.md`.
7. Add `smartcampus://reset-password` to Supabase Authentication redirect URLs
   if password recovery is being tested.

`app_config.local.json` is local configuration and must not be committed or
shared publicly.

## Run from Android Studio

Open the `app` folder as the Flutter project. In the Flutter run configuration,
add this under **Additional run args**:

```text
--dart-define-from-file=config/app_config.local.json
```

Select an Android emulator or USB-debugging phone, then run `lib/main.dart`.

The equivalent PowerShell command from the `app` folder is:

```powershell
$flutter = "C:\Users\danie\develop\flutter_windows_3.47.9-stable\flutter\bin\flutter.bat"
& $flutter run --dart-define-from-file="config/app_config.local.json"
```

## Export a test APK

### One-click export on the development computer

1. Open the project root in Windows File Explorer.
2. Double-click `export_apk.bat`.
3. Keep the window open while Flutter restores packages and builds the app.
4. When successful, File Explorer opens with the APK selected.

The generated APK is:

```text
app\build\app\outputs\flutter-apk\app-release.apk
```

The script checks the Flutter path, project files, Supabase configuration and
Windows account. It uses a private Gradle cache at
`%LOCALAPPDATA%\UniServe\gradle` so old or sandbox-owned Gradle files do not
break the export.

### Export on another computer

Install Flutter and Android Studio, then update `FLUTTER_BAT` and `FLUTTER_SDK`
near the top of `export_apk.bat`. Alternatively, from the `app` folder run:

```powershell
flutter build apk --release --dart-define-from-file="config/app_config.local.json"
```

The current release configuration uses the Android debug signing key, so the
APK is intended for FYP demonstration and direct testing. A private production
keystore is required before Play Store distribution.

## App usage guide

### First launch

1. Open UniServe and wait for the startup animation.
2. Use the bottom navigation bar to select **Student** or **Staff**.
3. Sign in with the matching Supabase account role.
4. Use **Account → Appearance** to select Light, Dark, System or the signature **UniServe** theme. The selection is remembered after restart; retired beta themes are no longer offered.

### Student guide

#### Book a room

1. Open **Book a space** and choose a campus block.
2. Use **Room status** to select a date, time and duration and inspect availability.
3. Select **Book a room**, choose the room and confirm a one- or two-hour booking.
4. Open **My bookings** to review confirmed bookings.

#### Take attendance

1. Open **Check in** during the scheduled class.
2. Scan the staff QR code or enter the six-digit code manually.
3. Submit the code. The app displays the linked room and schedule when accepted.
4. Use **Attendance today** to see red classes awaiting attendance and green completed classes.

#### Report a maintenance issue

1. Open **Report an issue**.
2. Choose a campus area, add the exact location and enter a clear description.
3. Optionally select a photo from the device gallery.
4. Submit the report and follow its status in the request list. Submitted reports can be edited or deleted before facilities work begins.

#### Schedule, announcements and messages

- **Schedule** shows only classes in which the student is enrolled.
- **Announcements** displays staff updates; important information can also appear on Home.
- **Messages → Student community** opens the student discussion area.
- **Messages → Chat with staff** lets the student choose an active staff account.

#### My Account

Open **My account** to change the displayed full name, choose a profile avatar or
update the password. The email comes from the signed-in Supabase account.

### Staff guide

#### Create a class

1. Open **Schedule** and select **Add class**.
2. Choose Monday–Sunday, room, start time and end time.
3. Select the students who belong to the class.
4. Save the class. Its creator and enrolled students can see it; unrelated Staff/Admin cannot.

#### Generate attendance

1. Open **Attendance** between three hours before class and the class end time.
2. Select the building/room and matching class schedule.
3. Press **Generate code** and display the unique QR or six-digit code. Reopening restores an active code.
4. Open the class attendance panel to review the roster, status and reported IP/device.
5. Correct a status when necessary; the audit retains the original check-in evidence.
6. Explicitly replace or end the session when required.

#### Maintenance, announcements and private chat

- Open **Maintenance** to review reports and update their progress status.
- Open **Announcements** to publish, edit or delete campus messages.
- Open **Messages**, select a student and use the private conversation.
- Changes are stored in Supabase and synchronize to other signed-in devices.

### Admin guide

1. Sign in through Staff using an account whose database role is `admin`.
2. Use **Announcements** to manage campus-wide notices.
3. Open **Messages** to review the Student Community.
4. Delete inappropriate community messages when necessary.
5. Admin accounts have no Student private-chat selector by design.

## Verification

Before a demonstration, run from the `app` folder:

```powershell
flutter analyze
flutter test
```

Latest local verification, **8 December 2026**: Flutter analysis reports no issues;
**140 Flutter tests pass**. Database/security audits and outstanding physical-device
checks are documented in the handoff. The film has a separate independent review.

## Current limitations and next work

- Android FCM, queued Edge Function delivery and scheduled booking reminders are configured; delivery still depends on device notification permissions, token health and backend configuration. See the handoff for verified cases and remaining device tests.
- AI-assisted support uses Gemini for private Staff-reviewed drafts, grounds answers in a Staff-managed approved knowledge base and safely falls back to the Mock provider when the model, quota, or Edge Function is unavailable; automatic conversation summarization remains a later AI phase.
- Reporting & Analytics Dashboard is not part of the approved six-module implementation.
- Owner cancellation is implemented and Migration032 is user-confirmed applied. A staff booking-approval workflow is not part of the current UI.
- Schedule ownership, editing/archiving and conflict guards are implemented; a complete Admin account-management console is outside the current scope.
- The Android release uses debug signing and requires production signing before store release.
- iOS packaging and App Store deployment have not been completed.
- More integration, accessibility, offline/error and multi-device tests are required before production use.

## Supporting documentation

- `app/docs/PROJECT_HANDOFF.md` — canonical status and new-AI onboarding context
- `app/docs/supabase_setup.md` — backend configuration and demo accounts
- `app/docs/database_design.md` — relational data design and RLS goals
- `app/docs/BOOKING_CANCELLATION_AUDIT.md` — cancellation access, concurrency and compatibility audit
- `app/docs/phase_0_scope_and_architecture.md` — approved scope and architecture
- `app/supabase/migrations/` — executable database history

