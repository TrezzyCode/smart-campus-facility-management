# Supabase setup

## Use an already configured UniServe project

Request its Project URL and client Publishable key from the maintainer and enter
them in `config/app_config.local.json`. Obtain a confirmed test account on that
same project. Every computer connects to the same cloud database; no original PC
path or local database server is needed. Skip SQL installation for this option.

From the `app` folder, run `dart run tools/verify_supabase_connection.dart` to
check network access and key acceptance without exposing the key. Then select
the shared **UniServe** configuration in Android Studio and run it.

## Create a new project

1. Create your own Supabase project. Enable Email/Password under Authentication.
2. For a **new, empty project**, execute [`supabase/fresh_install.sql`](../supabase/fresh_install.sql)
   in SQL Editor. It combines migrations 001–033 in filename order. Alternatively,
   execute the individual migration files in that order. Existing deployments use
   **only missing migrations**, not the fresh-install bundle.
3. Create users in Authentication. The profile trigger creates their profile rows.
   New users default to Student. As the project owner, use SQL Editor to assign
   `staff` or `admin` only to accounts you control, for example:

```sql
update public.profiles
set role = 'staff', student_id = null, is_active = true
where email = 'staff@example.com';
```

   For an Admin account, use the same owner-only SQL with `role = 'admin'` and
   that account's email. Email suffixes do not automatically assign privileged roles.
   `supabase/seed.sql` is an optional demo-profile update only: create all three
   Auth users named in that file first, or skip it and use your own accounts.
   Never execute the seed on an unrelated production project.

4. Ensure test users are confirmed according to your project's email policy.
5. Add `smartcampus://reset-password` under Authentication redirect URLs. Configure
   your Site URL and recovery email settings for your deployment. Request a new
   reset email after changing redirect settings.
6. Copy `config/app_config.example.json` to `config/app_config.local.json` and supply
   the project URL and client publishable key. Never use the service-role key here.
   Keep the placeholders out of your working configuration. This client file is
   needed for real sign-in but not for the UI-only preview. It does not deploy
   tables, functions or users; the SQL/Auth steps above must also be completed.
7. Run Flutter with `--dart-define-from-file=config/app_config.local.json`.

Supabase Storage buckets and protected functions are created by the migrations.
Do not expose private buckets or disable policies to work around permission errors.
Class creation and attendance require an active Staff/Admin owner; students must
be enrolled in the class. A Staff/Admin account does not gain access to another
teacher's private course roster or attendance evidence.

Owner maintenance edit/delete is available only while a report is submitted.
Booking cancellation is owner-only and only before its start time. Both are checked
by server functions; device clock changes cannot grant cancellation permission.

## Optional AI drafts

Deploy `supabase/functions/generate-ai-draft` to your own project and set its
`GEMINI_API_KEY` as an Edge Function secret. The handler validates the signed-in
caller itself; configure the legacy Verify JWT switch according to the function
README. The Staff must approve a draft before it is sent. No model credentials
belong in Flutter. Unavailable models use the existing fallback draft workflow.

## Optional push

See [push setup](push_notifications_setup.md). No real endpoints or credentials
are distributed in the setup scripts. Always replace the Cron project placeholder.
