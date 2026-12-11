-- GENERATED: python tool/build_supabase_install.py
-- FOR A NEW, EMPTY SUPABASE PROJECT ONLY.
-- Existing projects apply only their missing migration files.
-- Includes every migration in filename order; do not edit this bundle.

-- BEGIN MIGRATION 202611080001_auth_profiles.sql sha256=ddc408022ca19c8b937f838e8cb08f55c9f25aa999df1fba214265b03c91375d
begin;

do $$
begin
  create type public.campus_role as enum ('student', 'staff', 'admin');
exception
  when duplicate_object then null;
end
$$;

create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text not null unique,
  full_name text not null,
  role public.campus_role not null default 'student',
  student_id text unique,
  staff_id text unique,
  department text,
  avatar_path text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profiles_email_normalized check (email = lower(trim(email))),
  constraint profiles_identity_matches_role check (
    (role = 'student' and staff_id is null)
    or (role in ('staff', 'admin') and student_id is null)
  )
);

create table if not exists public.audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid references public.profiles (id) on delete set null,
  action text not null,
  entity_type text not null,
  entity_id uuid,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists profiles_set_updated_at on public.profiles;
create trigger profiles_set_updated_at
before update on public.profiles
for each row execute function public.set_updated_at();

create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  profile_name text;
begin
  profile_name := nullif(trim(new.raw_user_meta_data ->> 'full_name'), '');

  insert into public.profiles (id, email, full_name)
  values (
    new.id,
    lower(trim(coalesce(new.email, ''))),
    coalesce(profile_name, split_part(coalesce(new.email, 'Campus user'), '@', 1))
  );

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_auth_user();

create or replace function public.current_campus_role()
returns public.campus_role
language sql
stable
security definer
set search_path = ''
as $$
  select role
  from public.profiles
  where id = (select auth.uid()) and is_active;
$$;

create or replace function public.is_campus_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select public.current_campus_role() = 'admin'), false);
$$;

create or replace function public.admin_set_user_access(
  target_user_id uuid,
  target_role public.campus_role,
  target_is_active boolean
)
returns public.profiles
language plpgsql
security definer
set search_path = ''
as $$
declare
  updated_profile public.profiles;
begin
  if not public.is_campus_admin() then
    raise exception 'Administrator access required';
  end if;

  if target_user_id = (select auth.uid()) and
      (target_role <> 'admin' or not target_is_active) then
    raise exception 'An administrator cannot remove their own access';
  end if;

  update public.profiles
  set role = target_role,
      is_active = target_is_active,
      student_id = case when target_role = 'student' then student_id else null end,
      staff_id = case when target_role in ('staff', 'admin') then staff_id else null end
  where id = target_user_id
  returning * into updated_profile;

  if updated_profile.id is null then
    raise exception 'Profile not found';
  end if;

  insert into public.audit_logs (
    actor_id,
    action,
    entity_type,
    entity_id,
    metadata
  ) values (
    (select auth.uid()),
    'user_access_updated',
    'profile',
    target_user_id,
    jsonb_build_object('role', target_role, 'is_active', target_is_active)
  );

  return updated_profile;
end;
$$;

alter table public.profiles enable row level security;
alter table public.audit_logs enable row level security;

revoke all on table public.profiles from anon, authenticated;
revoke all on table public.audit_logs from anon, authenticated;

grant select on table public.profiles to authenticated;
grant update (full_name, department, avatar_path) on table public.profiles to authenticated;
grant select on table public.audit_logs to authenticated;

revoke all on function public.admin_set_user_access(uuid, public.campus_role, boolean) from public;
grant execute on function public.admin_set_user_access(uuid, public.campus_role, boolean) to authenticated;
grant execute on function public.current_campus_role() to authenticated;
grant execute on function public.is_campus_admin() to authenticated;

create policy profiles_select_own_or_admin
on public.profiles
for select
to authenticated
using (id = (select auth.uid()) or public.is_campus_admin());

create policy profiles_update_own
on public.profiles
for update
to authenticated
using (id = (select auth.uid()) and is_active)
with check (id = (select auth.uid()) and is_active);

create policy audit_logs_admin_select
on public.audit_logs
for select
to authenticated
using (public.is_campus_admin());

commit;
-- END MIGRATION 202611080001_auth_profiles.sql

-- BEGIN MIGRATION 202611080002_facilities_attendance_booking.sql sha256=6dcb0d61d845cc84df42d73888e71a229d2f851363f022d32828af7cc3922d45
begin;

do $$
begin
  create type public.booking_status as enum ('confirmed', 'cancelled');
exception
  when duplicate_object then null;
end
$$;

create table if not exists public.campus_rooms (
  id text primary key,
  block text not null,
  code text not null unique,
  name text not null,
  capacity integer not null check (capacity > 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.room_bookings (
  id uuid primary key default gen_random_uuid(),
  room_id text not null references public.campus_rooms (id),
  user_id uuid not null references public.profiles (id) on delete cascade,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  status public.booking_status not null default 'confirmed',
  created_at timestamptz not null default now(),
  constraint room_booking_positive_duration check (ends_at > starts_at),
  constraint room_booking_max_two_hours check (
    ends_at - starts_at <= interval '2 hours'
  )
);

create index if not exists room_bookings_room_time_idx
on public.room_bookings (room_id, starts_at, ends_at)
where status = 'confirmed';

create table if not exists public.attendance_sessions (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[0-9]{6}$'),
  created_by uuid not null references public.profiles (id) on delete cascade,
  location text not null,
  schedule_label text not null,
  starts_at timestamptz not null default now(),
  expires_at timestamptz not null,
  ended_at timestamptz,
  created_at timestamptz not null default now(),
  constraint attendance_session_expiry_after_start check (expires_at > starts_at)
);

create index if not exists attendance_sessions_code_active_idx
on public.attendance_sessions (code, expires_at)
where ended_at is null;

create table if not exists public.attendance_records (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.attendance_sessions (id) on delete cascade,
  student_id uuid not null references public.profiles (id) on delete cascade,
  device_name text not null,
  local_ip inet,
  checked_in_at timestamptz not null default now(),
  unique (session_id, student_id)
);

insert into public.campus_rooms (id, block, code, name, capacity)
values
  ('A001', 'Block A', 'Room A001', 'Seminar Room', 24),
  ('A002', 'Block A', 'Room A002', 'Tutorial Room', 30),
  ('A003', 'Block A', 'Room A003', 'Study Room', 8),
  ('B101', 'Block B', 'Room B101', 'Lecture Room', 60),
  ('B102', 'Block B', 'Room B102', 'Computer Lab', 40),
  ('B103', 'Block B', 'Room B103', 'Project Room', 12),
  ('C201', 'Block C', 'Room C201', 'Innovation Lab', 24),
  ('C202', 'Block C', 'Room C202', 'Discussion Room', 10),
  ('C203', 'Block C', 'Room C203', 'Multipurpose Room', 80)
on conflict (id) do update
set block = excluded.block,
    code = excluded.code,
    name = excluded.name,
    capacity = excluded.capacity,
    is_active = true;

create or replace function public.get_room_availability(
  requested_start timestamptz,
  requested_end timestamptz
)
returns table (room_id text, is_booked boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select
    room.id,
    exists (
      select 1
      from public.room_bookings as booking
      where booking.room_id = room.id
        and booking.status = 'confirmed'
        and booking.starts_at < requested_end
        and booking.ends_at > requested_start
    )
  from public.campus_rooms as room
  where room.is_active
  order by room.code;
$$;

create or replace function public.create_room_booking(
  target_room_id text,
  requested_start timestamptz,
  requested_end timestamptz
)
returns public.room_bookings
language plpgsql
security definer
set search_path = ''
as $$
declare
  local_start timestamp;
  local_end timestamp;
  created_booking public.room_bookings;
begin
  if (select auth.uid()) is null then
    raise exception 'Authentication required';
  end if;

  if public.current_campus_role() is null then
    raise exception 'Account is inactive or not authorized';
  end if;

  if requested_start <= now() then
    raise exception 'Booking must start in the future';
  end if;

  if requested_end <= requested_start or
      requested_end - requested_start > interval '2 hours' then
    raise exception 'A booking may not exceed two hours';
  end if;

  local_start := requested_start at time zone 'Asia/Kuala_Lumpur';
  local_end := requested_end at time zone 'Asia/Kuala_Lumpur';
  if local_start::date <> local_end::date or
      local_start::time < time '08:00' or
      local_end::time > time '20:00' then
    raise exception 'Booking is outside campus opening hours';
  end if;

  if not exists (
    select 1 from public.campus_rooms
    where id = target_room_id and is_active
  ) then
    raise exception 'Room not found';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(target_room_id, 0));

  if exists (
    select 1
    from public.room_bookings
    where room_id = target_room_id
      and status = 'confirmed'
      and starts_at < requested_end
      and ends_at > requested_start
  ) then
    raise exception 'Room is already booked for this time';
  end if;

  insert into public.room_bookings (room_id, user_id, starts_at, ends_at)
  values (target_room_id, (select auth.uid()), requested_start, requested_end)
  returning * into created_booking;

  return created_booking;
end;
$$;

create or replace function public.create_attendance_session(
  session_location text,
  session_schedule text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  generated_code text;
  created_session public.attendance_sessions;
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;

  update public.attendance_sessions
  set ended_at = now()
  where created_by = (select auth.uid())
    and ended_at is null
    and expires_at > now();

  loop
    generated_code := lpad(floor(random() * 1000000)::integer::text, 6, '0');
    exit when not exists (
      select 1 from public.attendance_sessions where code = generated_code
    );
  end loop;

  insert into public.attendance_sessions (
    code,
    created_by,
    location,
    schedule_label,
    expires_at
  ) values (
    generated_code,
    (select auth.uid()),
    trim(session_location),
    trim(session_schedule),
    now() + interval '15 minutes'
  )
  returning * into created_session;

  return to_jsonb(created_session);
end;
$$;

create or replace function public.check_in_attendance(
  session_code text,
  student_device_name text,
  student_local_ip inet default null
)
returns table (
  session_id uuid,
  location text,
  schedule_label text,
  checked_in_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_session public.attendance_sessions;
  recorded_at timestamptz;
begin
  if public.current_campus_role() <> 'student' then
    raise exception 'Student access required';
  end if;

  select * into target_session
  from public.attendance_sessions
  where code = trim(session_code)
    and ended_at is null;

  if target_session.id is null then
    raise exception 'Attendance session not found';
  end if;

  if target_session.expires_at <= now() then
    raise exception 'Attendance session has expired';
  end if;

  insert into public.attendance_records (
    session_id,
    student_id,
    device_name,
    local_ip
  ) values (
    target_session.id,
    (select auth.uid()),
    left(coalesce(nullif(trim(student_device_name), ''), 'Unknown device'), 120),
    student_local_ip
  )
  on conflict (session_id, student_id) do update
  set device_name = excluded.device_name,
      local_ip = excluded.local_ip
  returning attendance_records.checked_in_at into recorded_at;

  return query
  select
    target_session.id,
    target_session.location,
    target_session.schedule_label,
    recorded_at;
end;
$$;

create or replace function public.end_attendance_session(
  target_session_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.attendance_sessions
  set ended_at = now()
  where id = target_session_id
    and created_by = (select auth.uid())
    and public.current_campus_role() in ('staff', 'admin');

  if not found then
    raise exception 'Attendance session not found or not authorized';
  end if;
end;
$$;

alter table public.campus_rooms enable row level security;
alter table public.room_bookings enable row level security;
alter table public.attendance_sessions enable row level security;
alter table public.attendance_records enable row level security;

revoke all on table public.campus_rooms from anon, authenticated;
revoke all on table public.room_bookings from anon, authenticated;
revoke all on table public.attendance_sessions from anon, authenticated;
revoke all on table public.attendance_records from anon, authenticated;

grant select on table public.campus_rooms to authenticated;
grant select on table public.room_bookings to authenticated;
grant select on table public.attendance_sessions to authenticated;
grant select on table public.attendance_records to authenticated;

create policy campus_rooms_authenticated_select
on public.campus_rooms for select to authenticated using (true);

create policy room_bookings_own_or_staff_select
on public.room_bookings for select to authenticated
using (
  user_id = (select auth.uid()) or
  public.current_campus_role() in ('staff', 'admin')
);

create policy attendance_sessions_staff_select
on public.attendance_sessions for select to authenticated
using (
  created_by = (select auth.uid()) or
  public.current_campus_role() = 'admin'
);

create policy attendance_records_own_or_staff_select
on public.attendance_records for select to authenticated
using (
  student_id = (select auth.uid()) or
  public.current_campus_role() in ('staff', 'admin')
);

revoke all on function public.get_room_availability(timestamptz, timestamptz) from public;
revoke all on function public.create_room_booking(text, timestamptz, timestamptz) from public;
revoke all on function public.create_attendance_session(text, text) from public;
revoke all on function public.check_in_attendance(text, text, inet) from public;
revoke all on function public.end_attendance_session(uuid) from public;

grant execute on function public.get_room_availability(timestamptz, timestamptz) to authenticated;
grant execute on function public.create_room_booking(text, timestamptz, timestamptz) to authenticated;
grant execute on function public.create_attendance_session(text, text) to authenticated;
grant execute on function public.check_in_attendance(text, text, inet) to authenticated;
grant execute on function public.end_attendance_session(uuid) to authenticated;

commit;
-- END MIGRATION 202611080002_facilities_attendance_booking.sql

-- BEGIN MIGRATION 202611080003_schedule_attendance_profile.sql sha256=07bcf4de7ff4352f79be03497daf310803c19eafd9e6115bc95be3660a744aeb
begin;

create table if not exists public.class_schedules (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 2 and 120),
  room_id text not null references public.campus_rooms (id),
  weekday smallint not null check (weekday between 1 and 7),
  starts_at time not null,
  ends_at time not null,
  created_by uuid not null references public.profiles (id) on delete cascade,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint class_schedule_positive_duration check (ends_at > starts_at)
);

create index if not exists class_schedules_day_room_idx
on public.class_schedules (weekday, room_id, starts_at)
where is_active;

drop trigger if exists class_schedules_set_updated_at on public.class_schedules;
create trigger class_schedules_set_updated_at
before update on public.class_schedules
for each row execute function public.set_updated_at();

alter table public.attendance_sessions
  add column if not exists room_id text references public.campus_rooms (id),
  add column if not exists schedule_id uuid references public.class_schedules (id) on delete set null;

create or replace function public.create_class_schedule(
  class_title text,
  target_room_id text,
  class_weekday smallint,
  class_start time,
  class_end time
)
returns public.class_schedules
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_schedule public.class_schedules;
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;
  if trim(class_title) = '' then
    raise exception 'Course title is required';
  end if;
  if class_weekday not between 1 and 7 then
    raise exception 'Choose a valid weekday';
  end if;
  if class_end <= class_start then
    raise exception 'Class end time must be after its start time';
  end if;
  if not exists (
    select 1 from public.campus_rooms
    where id = target_room_id and is_active
  ) then
    raise exception 'Room not found';
  end if;
  if exists (
    select 1 from public.class_schedules
    where room_id = target_room_id
      and weekday = class_weekday
      and is_active
      and starts_at < class_end
      and ends_at > class_start
  ) then
    raise exception 'This room already has a class during that time';
  end if;

  insert into public.class_schedules (
    title, room_id, weekday, starts_at, ends_at, created_by
  ) values (
    trim(class_title), target_room_id, class_weekday, class_start, class_end,
    (select auth.uid())
  ) returning * into created_schedule;
  return created_schedule;
end;
$$;

drop function if exists public.create_attendance_session(text, text);
create function public.create_attendance_session(
  session_room_id text,
  session_schedule_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  generated_code text;
  selected_room public.campus_rooms;
  selected_schedule public.class_schedules;
  created_session public.attendance_sessions;
  display_location text;
  display_schedule text;
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;

  select * into selected_room from public.campus_rooms
  where id = session_room_id and is_active;
  if selected_room.id is null then
    raise exception 'Room not found';
  end if;

  if session_schedule_id is not null then
    select * into selected_schedule from public.class_schedules
    where id = session_schedule_id and is_active;
    if selected_schedule.id is null then
      raise exception 'Schedule not found';
    end if;
    if selected_schedule.room_id <> session_room_id then
      raise exception 'The selected schedule belongs to another room';
    end if;
    display_schedule := selected_schedule.title || ' · ' ||
      to_char(selected_schedule.starts_at, 'HH24:MI') || '–' ||
      to_char(selected_schedule.ends_at, 'HH24:MI');
  else
    display_schedule := 'Ad-hoc attendance session';
  end if;
  display_location := selected_room.block || ' · ' || selected_room.code ||
    ' · ' || selected_room.name;

  update public.attendance_sessions set ended_at = now()
  where created_by = (select auth.uid())
    and ended_at is null and expires_at > now();

  loop
    generated_code := lpad(floor(random() * 1000000)::integer::text, 6, '0');
    exit when not exists (
      select 1 from public.attendance_sessions where code = generated_code
    );
  end loop;

  insert into public.attendance_sessions (
    code, created_by, room_id, schedule_id, location, schedule_label, expires_at
  ) values (
    generated_code, (select auth.uid()), selected_room.id,
    selected_schedule.id, display_location, display_schedule,
    clock_timestamp() + interval '15 minutes'
  ) returning * into created_session;

  return to_jsonb(created_session);
end;
$$;

-- Keep the displayed name usable even when no metadata was supplied.
create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  profile_name text;
  email_name text;
begin
  profile_name := nullif(trim(new.raw_user_meta_data ->> 'full_name'), '');
  email_name := split_part(coalesce(new.email, 'Campus user'), '@', 1);
  insert into public.profiles (id, email, full_name)
  values (
    new.id,
    lower(trim(coalesce(new.email, ''))),
    coalesce(profile_name, left(email_name, 5))
  );
  return new;
end;
$$;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'avatars', 'avatars', true, 5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists avatar_public_read on storage.objects;
create policy avatar_public_read on storage.objects for select
using (bucket_id = 'avatars');

drop policy if exists avatar_owner_insert on storage.objects;
create policy avatar_owner_insert on storage.objects for insert to authenticated
with check (
  bucket_id = 'avatars' and
  (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists avatar_owner_update on storage.objects;
create policy avatar_owner_update on storage.objects for update to authenticated
using (
  bucket_id = 'avatars' and
  (storage.foldername(name))[1] = (select auth.uid())::text
)
with check (
  bucket_id = 'avatars' and
  (storage.foldername(name))[1] = (select auth.uid())::text
);

alter table public.class_schedules enable row level security;
revoke all on table public.class_schedules from anon, authenticated;
grant select on table public.class_schedules to authenticated;

drop policy if exists class_schedules_authenticated_select on public.class_schedules;
create policy class_schedules_authenticated_select
on public.class_schedules for select to authenticated using (is_active);

revoke all on function public.create_class_schedule(text, text, smallint, time, time) from public;
revoke all on function public.create_attendance_session(text, uuid) from public;
grant execute on function public.create_class_schedule(text, text, smallint, time, time) to authenticated;
grant execute on function public.create_attendance_session(text, uuid) to authenticated;

commit;
-- END MIGRATION 202611080003_schedule_attendance_profile.sql

-- BEGIN MIGRATION 202611080004_booking_local_time.sql sha256=35737c02a4f104e69b605c738b1d7037c41b93bb03699a67b092acb0c0813844
begin;

create or replace function public.create_room_booking_local(
  target_room_id text,
  booking_date date,
  start_time time,
  end_time time
)
returns public.room_bookings
language plpgsql
security definer
set search_path = ''
as $$
declare
  requested_start timestamptz;
  requested_end timestamptz;
  created_booking public.room_bookings;
begin
  if (select auth.uid()) is null then
    raise exception 'Authentication required';
  end if;
  if public.current_campus_role() is null then
    raise exception 'Account is inactive or not authorized';
  end if;
  if start_time < time '08:00' or end_time > time '20:00' then
    raise exception 'Booking is outside campus opening hours';
  end if;
  if end_time <= start_time or end_time - start_time > interval '2 hours' then
    raise exception 'A booking may not exceed two hours';
  end if;

  -- The app sends campus wall-clock values as date + HH:mm. Construct the
  -- timestamp here so a phone or browser timezone cannot shift the booking.
  requested_start := (booking_date + start_time)
    at time zone 'Asia/Kuala_Lumpur';
  requested_end := (booking_date + end_time)
    at time zone 'Asia/Kuala_Lumpur';

  if requested_start <= now() then
    raise exception 'Booking must start in the future';
  end if;
  if not exists (
    select 1 from public.campus_rooms
    where id = target_room_id and is_active
  ) then
    raise exception 'Room not found';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(target_room_id, 0));
  if exists (
    select 1 from public.room_bookings
    where room_id = target_room_id
      and status = 'confirmed'
      and starts_at < requested_end
      and ends_at > requested_start
  ) then
    raise exception 'Room is already booked for this time';
  end if;

  insert into public.room_bookings (room_id, user_id, starts_at, ends_at)
  values (
    target_room_id,
    (select auth.uid()),
    requested_start,
    requested_end
  ) returning * into created_booking;
  return created_booking;
end;
$$;

revoke all on function public.create_room_booking_local(text, date, time, time)
from public;
grant execute on function public.create_room_booking_local(text, date, time, time)
to authenticated;

commit;
-- END MIGRATION 202611080004_booking_local_time.sql

-- BEGIN MIGRATION 202611080005_attendance_announcements.sql sha256=ba562ab202328c2bcd5776c7c3f5451d80b453472ce9180bca60f971f102e831
begin;

create or replace function public.campus_current_datetime()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select to_char(
    now() at time zone 'Asia/Kuala_Lumpur',
    'YYYY-MM-DD"T"HH24:MI:SS'
  );
$$;

-- Fix PostgreSQL 42702: the original ON CONFLICT column names collided with
-- the function's TABLE output variables.
create or replace function public.check_in_attendance(
  session_code text,
  student_device_name text,
  student_local_ip inet default null
)
returns table (
  session_id uuid,
  location text,
  schedule_label text,
  checked_in_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_session public.attendance_sessions;
  recorded_at timestamptz;
begin
  if public.current_campus_role() <> 'student' then
    raise exception 'Student access required';
  end if;

  select attendance_sessions.* into target_session
  from public.attendance_sessions
  where attendance_sessions.code = trim(session_code)
    and attendance_sessions.ended_at is null;

  if target_session.id is null then
    raise exception 'Attendance session not found';
  end if;
  if target_session.expires_at <= now() then
    raise exception 'Attendance session has expired';
  end if;

  insert into public.attendance_records (
    session_id, student_id, device_name, local_ip
  ) values (
    target_session.id,
    (select auth.uid()),
    left(coalesce(nullif(trim(student_device_name), ''), 'Unknown device'), 120),
    student_local_ip
  )
  on conflict on constraint attendance_records_session_id_student_id_key
  do update set
    device_name = excluded.device_name,
    local_ip = excluded.local_ip
  returning attendance_records.checked_in_at into recorded_at;

  return query select
    target_session.id,
    target_session.location,
    target_session.schedule_label,
    recorded_at;
end;
$$;

create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 3 and 120),
  message text not null check (char_length(trim(message)) between 3 and 1200),
  priority text not null default 'normal'
    check (priority in ('normal', 'important', 'urgent')),
  created_by uuid not null references public.profiles (id) on delete cascade,
  published_at timestamptz not null default now(),
  expires_at timestamptz,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  constraint announcement_expiry_after_publish check (
    expires_at is null or expires_at > published_at
  )
);

create table if not exists public.announcement_reads (
  announcement_id uuid not null references public.announcements (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  read_at timestamptz not null default now(),
  primary key (announcement_id, user_id)
);

create index if not exists announcements_current_idx
on public.announcements (published_at desc)
where is_active;

create or replace function public.publish_announcement(
  announcement_title text,
  announcement_message text,
  announcement_priority text default 'important'
)
returns public.announcements
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_announcement public.announcements;
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;
  if announcement_priority not in ('normal', 'important', 'urgent') then
    raise exception 'Invalid announcement priority';
  end if;

  insert into public.announcements (
    title, message, priority, created_by
  ) values (
    trim(announcement_title),
    trim(announcement_message),
    announcement_priority,
    (select auth.uid())
  ) returning * into created_announcement;
  return created_announcement;
end;
$$;

create or replace function public.get_unread_announcements()
returns table (
  id uuid,
  title text,
  message text,
  priority text,
  published_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    announcement.id,
    announcement.title,
    announcement.message,
    announcement.priority,
    announcement.published_at
  from public.announcements as announcement
  where announcement.is_active
    and announcement.published_at <= now()
    and (announcement.expires_at is null or announcement.expires_at > now())
    and not exists (
      select 1 from public.announcement_reads as read_receipt
      where read_receipt.announcement_id = announcement.id
        and read_receipt.user_id = (select auth.uid())
    )
  order by
    case announcement.priority
      when 'urgent' then 0
      when 'important' then 1
      else 2
    end,
    announcement.published_at desc;
$$;

create or replace function public.mark_announcement_read(target_announcement_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is null then
    raise exception 'Authentication required';
  end if;
  insert into public.announcement_reads (announcement_id, user_id)
  values (target_announcement_id, (select auth.uid()))
  on conflict on constraint announcement_reads_pkey
  do update set read_at = now();
end;
$$;

alter table public.announcements enable row level security;
alter table public.announcement_reads enable row level security;
revoke all on table public.announcements from anon, authenticated;
revoke all on table public.announcement_reads from anon, authenticated;
grant select on table public.announcements to authenticated;
grant select on table public.announcement_reads to authenticated;

drop policy if exists announcements_authenticated_select on public.announcements;
create policy announcements_authenticated_select
on public.announcements for select to authenticated
using (
  is_active and published_at <= now() and
  (expires_at is null or expires_at > now())
);

drop policy if exists announcement_reads_own_select on public.announcement_reads;
create policy announcement_reads_own_select
on public.announcement_reads for select to authenticated
using (user_id = (select auth.uid()));

revoke all on function public.check_in_attendance(text, text, inet) from public;
revoke all on function public.campus_current_datetime() from public;
revoke all on function public.publish_announcement(text, text, text) from public;
revoke all on function public.get_unread_announcements() from public;
revoke all on function public.mark_announcement_read(uuid) from public;
grant execute on function public.check_in_attendance(text, text, inet) to authenticated;
grant execute on function public.campus_current_datetime() to authenticated;
grant execute on function public.publish_announcement(text, text, text) to authenticated;
grant execute on function public.get_unread_announcements() to authenticated;
grant execute on function public.mark_announcement_read(uuid) to authenticated;

commit;
-- END MIGRATION 202611080005_attendance_announcements.sql

-- BEGIN MIGRATION 202611080006_booking_availability_local.sql sha256=65c20ab51e8afaf64cba45b6ab44984b9258d472297fa2a5d02887bfdc547528
begin;

-- Query availability from campus wall-clock values. This mirrors
-- create_room_booking_local so device timezones cannot shift the window.
create or replace function public.get_room_availability_local(
  booking_date date,
  start_time time,
  end_time time
)
returns table (room_id text, is_booked boolean)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  requested_start timestamptz;
  requested_end timestamptz;
begin
  if (select auth.uid()) is null then
    raise exception 'Authentication required';
  end if;
  if end_time <= start_time then
    raise exception 'End time must be later than start time';
  end if;

  requested_start := (booking_date + start_time)
    at time zone 'Asia/Kuala_Lumpur';
  requested_end := (booking_date + end_time)
    at time zone 'Asia/Kuala_Lumpur';

  return query
  select
    room.id,
    exists (
      select 1
      from public.room_bookings as booking
      where booking.room_id = room.id
        and booking.status = 'confirmed'
        and booking.starts_at < requested_end
        and booking.ends_at > requested_start
    )
  from public.campus_rooms as room
  where room.is_active
  order by room.code;
end;
$$;

-- Return every confirmed interval for a campus calendar date. The client uses
-- this to explain why a room can be available now but booked at another time.
create or replace function public.get_room_booking_windows_local(
  booking_date date
)
returns table (room_id text, starts_at time, ends_at time)
language sql
stable
security definer
set search_path = ''
as $$
  select
    booking.room_id,
    (booking.starts_at at time zone 'Asia/Kuala_Lumpur')::time,
    (booking.ends_at at time zone 'Asia/Kuala_Lumpur')::time
  from public.room_bookings as booking
  where booking.status = 'confirmed'
    and (booking.starts_at at time zone 'Asia/Kuala_Lumpur')::date = booking_date
  order by booking.starts_at;
$$;

revoke all on function public.get_room_availability_local(date, time, time)
from public;
revoke all on function public.get_room_booking_windows_local(date)
from public;
grant execute on function public.get_room_availability_local(date, time, time)
to authenticated;
grant execute on function public.get_room_booking_windows_local(date)
to authenticated;

commit;
-- END MIGRATION 202611080006_booking_availability_local.sql

-- BEGIN MIGRATION 202611090007_announcement_management_realtime.sql sha256=e80c2809590447922c7e5d33c03f0e7b5610553240ce9d4d74fdb65a4e0d952d
begin;

alter table public.announcements
add column if not exists updated_at timestamptz not null default now();

drop function if exists public.get_unread_announcements();
create function public.get_unread_announcements()
returns table (
  id uuid,
  title text,
  message text,
  priority text,
  published_at timestamptz,
  updated_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    announcement.id,
    announcement.title,
    announcement.message,
    announcement.priority,
    announcement.published_at,
    announcement.updated_at
  from public.announcements as announcement
  where announcement.is_active
    and announcement.published_at <= now()
    and (announcement.expires_at is null or announcement.expires_at > now())
    and not exists (
      select 1 from public.announcement_reads as read_receipt
      where read_receipt.announcement_id = announcement.id
        and read_receipt.user_id = (select auth.uid())
    )
  order by
    case announcement.priority
      when 'urgent' then 0
      when 'important' then 1
      else 2
    end,
    announcement.published_at desc;
$$;

create or replace function public.update_announcement(
  target_announcement_id uuid,
  announcement_title text,
  announcement_message text,
  announcement_priority text
)
returns public.announcements
language plpgsql
security definer
set search_path = ''
as $$
declare
  changed_announcement public.announcements;
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;
  if char_length(trim(announcement_title)) not between 3 and 120 or
      char_length(trim(announcement_message)) not between 3 and 1200 then
    raise exception 'Announcement title or message is invalid';
  end if;
  if announcement_priority not in ('normal', 'important', 'urgent') then
    raise exception 'Invalid announcement priority';
  end if;

  update public.announcements
  set title = trim(announcement_title),
      message = trim(announcement_message),
      priority = announcement_priority,
      updated_at = now()
  where id = target_announcement_id
    and is_active
  returning * into changed_announcement;

  if changed_announcement.id is null then
    raise exception 'Announcement not found';
  end if;

  -- An edited announcement becomes unread so students see the correction.
  delete from public.announcement_reads
  where announcement_id = target_announcement_id;

  return changed_announcement;
end;
$$;

create or replace function public.delete_announcement(
  target_announcement_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;

  delete from public.announcements
  where id = target_announcement_id;

  if not found then
    raise exception 'Announcement not found';
  end if;
end;
$$;

alter table public.announcements replica identity full;

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'announcements'
  ) then
    alter publication supabase_realtime add table public.announcements;
  end if;
end;
$$;

revoke all on function public.update_announcement(uuid, text, text, text)
from public;
revoke all on function public.delete_announcement(uuid) from public;
grant execute on function public.update_announcement(uuid, text, text, text)
to authenticated;
grant execute on function public.delete_announcement(uuid) to authenticated;
grant execute on function public.get_unread_announcements() to authenticated;

commit;
-- END MIGRATION 202611090007_announcement_management_realtime.sql

-- BEGIN MIGRATION 202611090008_course_enrollment_attendance_maintenance.sql sha256=c36e0d5d0655cedbd0c40327f9738861a2a2d5b4822ede9ff4400b71cfe3ddc5
begin;

create table if not exists public.class_enrollments (
  schedule_id uuid not null references public.class_schedules (id) on delete cascade,
  student_id uuid not null references public.profiles (id) on delete cascade,
  enrolled_by uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (schedule_id, student_id)
);

create table if not exists public.maintenance_requests (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles (id) on delete cascade,
  location text not null check (char_length(trim(location)) between 2 and 160),
  description text not null check (char_length(trim(description)) between 3 and 1200),
  photo_path text,
  status text not null default 'submitted'
    check (status in ('submitted', 'assigned', 'progress', 'resolved')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists maintenance_requests_set_updated_at
on public.maintenance_requests;
create trigger maintenance_requests_set_updated_at
before update on public.maintenance_requests
for each row execute function public.set_updated_at();

create or replace function public.is_schedule_member(target_schedule_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.class_enrollments
    where schedule_id = target_schedule_id
      and student_id = (select auth.uid())
  );
$$;

create or replace function public.list_active_students()
returns table (id uuid, email text, full_name text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;
  return query
  select profile.id, profile.email, profile.full_name
  from public.profiles as profile
  where profile.role = 'student' and profile.is_active
  order by profile.full_name, profile.email;
end;
$$;

create or replace function public.create_class_schedule_with_students(
  class_title text,
  target_room_id text,
  class_weekday smallint,
  class_start time,
  class_end time,
  student_ids uuid[]
)
returns public.class_schedules
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_schedule public.class_schedules;
  requested_count integer;
  valid_count integer;
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;
  if char_length(trim(class_title)) < 2 then
    raise exception 'Course title is required';
  end if;
  if class_weekday not between 1 and 7 or class_end <= class_start then
    raise exception 'Choose a valid class day and time';
  end if;
  if not exists (
    select 1 from public.campus_rooms
    where id = target_room_id and is_active
  ) then
    raise exception 'Room not found';
  end if;
  if exists (
    select 1 from public.class_schedules
    where room_id = target_room_id
      and weekday = class_weekday
      and is_active
      and starts_at < class_end
      and ends_at > class_start
  ) then
    raise exception 'This room already has a class during that time';
  end if;

  requested_count := coalesce(array_length(student_ids, 1), 0);
  select count(*) into valid_count
  from public.profiles
  where id = any(coalesce(student_ids, array[]::uuid[]))
    and role = 'student' and is_active;
  if requested_count = 0 or valid_count <> requested_count then
    raise exception 'Choose at least one valid student';
  end if;

  insert into public.class_schedules (
    title, room_id, weekday, starts_at, ends_at, created_by
  ) values (
    trim(class_title), target_room_id, class_weekday, class_start, class_end,
    (select auth.uid())
  ) returning * into created_schedule;

  insert into public.class_enrollments (schedule_id, student_id, enrolled_by)
  select created_schedule.id, student_id, (select auth.uid())
  from unnest(student_ids) as student_id;

  return created_schedule;
end;
$$;

create or replace function public.create_attendance_session(
  session_room_id text,
  session_schedule_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  generated_code text;
  selected_room public.campus_rooms;
  selected_schedule public.class_schedules;
  created_session public.attendance_sessions;
  display_location text;
  display_schedule text;
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;
  if session_schedule_id is null then
    raise exception 'Choose a scheduled class';
  end if;

  select * into selected_room from public.campus_rooms
  where id = session_room_id and is_active;
  select * into selected_schedule from public.class_schedules
  where id = session_schedule_id and is_active;
  if selected_room.id is null or selected_schedule.id is null then
    raise exception 'Room or schedule not found';
  end if;
  if selected_schedule.room_id <> session_room_id then
    raise exception 'The selected schedule belongs to another room';
  end if;
  if selected_schedule.created_by <> (select auth.uid()) and
      public.current_campus_role() <> 'admin' then
    raise exception 'You can only take attendance for your own class';
  end if;

  display_location := selected_room.block || ' · ' || selected_room.code ||
    ' · ' || selected_room.name;
  display_schedule := selected_schedule.title || ' · ' ||
    to_char(selected_schedule.starts_at, 'HH24:MI') || '–' ||
    to_char(selected_schedule.ends_at, 'HH24:MI');

  update public.attendance_sessions set ended_at = now()
  where created_by = (select auth.uid())
    and ended_at is null and expires_at > now();

  loop
    generated_code := lpad(floor(random() * 1000000)::integer::text, 6, '0');
    exit when not exists (
      select 1 from public.attendance_sessions where code = generated_code
    );
  end loop;

  insert into public.attendance_sessions (
    code, created_by, room_id, schedule_id, location, schedule_label, expires_at
  ) values (
    generated_code, (select auth.uid()), selected_room.id,
    selected_schedule.id, display_location, display_schedule,
    clock_timestamp() + interval '15 minutes'
  ) returning * into created_session;
  return to_jsonb(created_session);
end;
$$;

drop function if exists public.check_in_attendance(text, text, inet);
create function public.check_in_attendance(
  session_code text,
  student_device_name text,
  student_local_ip inet default null
)
returns table (
  session_id uuid,
  location text,
  schedule_label text,
  checked_in_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_session public.attendance_sessions;
  recorded_at timestamptz;
begin
  if public.current_campus_role() <> 'student' then
    raise exception 'Student access required';
  end if;
  select attendance_sessions.* into target_session
  from public.attendance_sessions
  where attendance_sessions.code = trim(session_code)
    and attendance_sessions.ended_at is null;
  if target_session.id is null then
    raise exception 'Attendance session not found';
  end if;
  if target_session.expires_at <= now() then
    raise exception 'Attendance session has expired';
  end if;
  if target_session.schedule_id is null or
      not public.is_schedule_member(target_session.schedule_id) then
    raise exception 'You are not enrolled in this class';
  end if;

  perform pg_advisory_xact_lock(
    hashtextextended(
      target_session.schedule_id::text || ':' ||
      (select auth.uid())::text || ':' ||
      ((now() at time zone 'Asia/Kuala_Lumpur')::date)::text,
      0
    )
  );
  if exists (
    select 1
    from public.attendance_records as existing_record
    join public.attendance_sessions as existing_session
      on existing_session.id = existing_record.session_id
    where existing_session.schedule_id = target_session.schedule_id
      and existing_record.student_id = (select auth.uid())
      and (existing_session.starts_at at time zone 'Asia/Kuala_Lumpur')::date =
        (now() at time zone 'Asia/Kuala_Lumpur')::date
  ) then
    raise exception 'Attendance already recorded';
  end if;

  insert into public.attendance_records (
    session_id, student_id, device_name, local_ip
  ) values (
    target_session.id, (select auth.uid()),
    left(coalesce(nullif(trim(student_device_name), ''), 'Unknown device'), 120),
    student_local_ip
  ) returning attendance_records.checked_in_at into recorded_at;

  return query select target_session.id, target_session.location,
    target_session.schedule_label, recorded_at;
end;
$$;

create or replace function public.get_attendance_today()
returns table (
  schedule_id uuid,
  title text,
  room_code text,
  room_name text,
  block text,
  starts_at time,
  ends_at time,
  attended boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  campus_date date := (now() at time zone 'Asia/Kuala_Lumpur')::date;
  campus_weekday integer := extract(isodow from now() at time zone 'Asia/Kuala_Lumpur');
begin
  if public.current_campus_role() <> 'student' then
    raise exception 'Student access required';
  end if;
  return query
  select schedule.id, schedule.title, room.code, room.name, room.block,
    schedule.starts_at, schedule.ends_at,
    exists (
      select 1
      from public.attendance_sessions as session
      join public.attendance_records as record on record.session_id = session.id
      where session.schedule_id = schedule.id
        and record.student_id = (select auth.uid())
        and (session.starts_at at time zone 'Asia/Kuala_Lumpur')::date = campus_date
    )
  from public.class_schedules as schedule
  join public.class_enrollments as enrollment on enrollment.schedule_id = schedule.id
  join public.campus_rooms as room on room.id = schedule.room_id
  where enrollment.student_id = (select auth.uid())
    and schedule.is_active
    and schedule.weekday = campus_weekday
  order by schedule.starts_at;
end;
$$;

create or replace function public.create_maintenance_request(
  request_location text,
  request_description text,
  request_photo_path text default null
)
returns public.maintenance_requests
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_request public.maintenance_requests;
begin
  if public.current_campus_role() <> 'student' then
    raise exception 'Student access required';
  end if;
  insert into public.maintenance_requests (
    student_id, location, description, photo_path
  ) values (
    (select auth.uid()), trim(request_location), trim(request_description),
    nullif(trim(request_photo_path), '')
  ) returning * into created_request;
  return created_request;
end;
$$;

create or replace function public.update_maintenance_request_status(
  target_request_id uuid,
  next_status text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;
  if next_status not in ('submitted', 'assigned', 'progress', 'resolved') then
    raise exception 'Invalid maintenance status';
  end if;
  update public.maintenance_requests set status = next_status
  where id = target_request_id;
  if not found then
    raise exception 'Maintenance request not found';
  end if;
end;
$$;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'maintenance-photos', 'maintenance-photos', false, 5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists maintenance_photo_authenticated_read on storage.objects;
create policy maintenance_photo_authenticated_read on storage.objects
for select to authenticated using (bucket_id = 'maintenance-photos');
drop policy if exists maintenance_photo_owner_insert on storage.objects;
create policy maintenance_photo_owner_insert on storage.objects
for insert to authenticated with check (
  bucket_id = 'maintenance-photos' and
  (storage.foldername(name))[1] = (select auth.uid())::text
);

alter table public.class_enrollments enable row level security;
alter table public.maintenance_requests enable row level security;
revoke all on table public.class_enrollments from anon, authenticated;
revoke all on table public.maintenance_requests from anon, authenticated;
grant select on table public.class_enrollments to authenticated;
grant select on table public.maintenance_requests to authenticated;

drop policy if exists class_schedules_authenticated_select on public.class_schedules;
create policy class_schedules_enrolled_or_staff_select
on public.class_schedules for select to authenticated using (
  public.current_campus_role() in ('staff', 'admin') or
  public.is_schedule_member(id)
);
create policy class_enrollments_own_or_staff_select
on public.class_enrollments for select to authenticated using (
  student_id = (select auth.uid()) or
  public.current_campus_role() in ('staff', 'admin')
);
create policy maintenance_requests_own_or_staff_select
on public.maintenance_requests for select to authenticated using (
  student_id = (select auth.uid()) or
  public.current_campus_role() in ('staff', 'admin')
);

revoke all on function public.is_schedule_member(uuid) from public;
revoke all on function public.list_active_students() from public;
revoke all on function public.create_class_schedule_with_students(text, text, smallint, time, time, uuid[]) from public;
revoke all on function public.create_attendance_session(text, uuid) from public;
revoke all on function public.check_in_attendance(text, text, inet) from public;
revoke all on function public.get_attendance_today() from public;
revoke all on function public.create_maintenance_request(text, text, text) from public;
revoke all on function public.update_maintenance_request_status(uuid, text) from public;
grant execute on function public.is_schedule_member(uuid) to authenticated;
grant execute on function public.list_active_students() to authenticated;
grant execute on function public.create_class_schedule_with_students(text, text, smallint, time, time, uuid[]) to authenticated;
grant execute on function public.create_attendance_session(text, uuid) to authenticated;
grant execute on function public.check_in_attendance(text, text, inet) to authenticated;
grant execute on function public.get_attendance_today() to authenticated;
grant execute on function public.create_maintenance_request(text, text, text) to authenticated;
grant execute on function public.update_maintenance_request_status(uuid, text) to authenticated;

commit;
-- END MIGRATION 202611090008_course_enrollment_attendance_maintenance.sql

-- BEGIN MIGRATION 202611090009_messaging_and_attendance_windows.sql sha256=f3e1467142735f8fff74d4837ed6beb01135fca91e6d8dd7e31d1d18916034b1
begin;

create table if not exists public.community_messages (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references public.profiles (id) on delete cascade,
  sender_name text not null,
  body text not null check (char_length(trim(body)) between 1 and 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.direct_conversations (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles (id) on delete cascade,
  staff_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (student_id, staff_id)
);

create table if not exists public.direct_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.direct_conversations (id) on delete cascade,
  sender_id uuid not null references public.profiles (id) on delete cascade,
  sender_name text not null,
  body text not null check (char_length(trim(body)) between 1 and 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists community_messages_created_idx
on public.community_messages (created_at);
create index if not exists direct_messages_conversation_created_idx
on public.direct_messages (conversation_id, created_at);

drop trigger if exists community_messages_set_updated_at
on public.community_messages;
create trigger community_messages_set_updated_at
before update on public.community_messages
for each row execute function public.set_updated_at();

drop trigger if exists direct_messages_set_updated_at
on public.direct_messages;
create trigger direct_messages_set_updated_at
before update on public.direct_messages
for each row execute function public.set_updated_at();

create or replace function public.list_chat_contacts()
returns table (
  id uuid,
  full_name text,
  email text,
  avatar_path text,
  role text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  caller_role public.campus_role := public.current_campus_role();
begin
  if caller_role = 'student' then
    return query
    select profile.id, profile.full_name, profile.email, profile.avatar_path,
      profile.role::text
    from public.profiles as profile
    where profile.role = 'staff' and profile.is_active
    order by profile.full_name;
  elsif caller_role = 'staff' then
    return query
    select profile.id, profile.full_name, profile.email, profile.avatar_path,
      profile.role::text
    from public.profiles as profile
    where profile.role = 'student' and profile.is_active
    order by profile.full_name;
  elsif caller_role = 'admin' then
    return;
  else
    raise exception 'Active campus account required';
  end if;
end;
$$;

create or replace function public.get_or_create_direct_conversation(
  target_user_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller_id uuid := (select auth.uid());
  caller_role public.campus_role := public.current_campus_role();
  target_role public.campus_role;
  target_conversation_id uuid;
  selected_student_id uuid;
  selected_staff_id uuid;
begin
  select role into target_role from public.profiles
  where id = target_user_id and is_active;
  if caller_role = 'student' and target_role = 'staff' then
    selected_student_id := caller_id;
    selected_staff_id := target_user_id;
  elsif caller_role = 'staff' and target_role = 'student' then
    selected_student_id := target_user_id;
    selected_staff_id := caller_id;
  else
    raise exception 'Private messages are only available between students and staff';
  end if;

  insert into public.direct_conversations (student_id, staff_id)
  values (selected_student_id, selected_staff_id)
  on conflict (student_id, staff_id) do update
    set student_id = excluded.student_id
  returning id into target_conversation_id;
  return target_conversation_id;
end;
$$;

create or replace function public.send_community_message(message_body text)
returns public.community_messages
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_message public.community_messages;
  profile public.profiles;
begin
  select * into profile from public.profiles
  where id = (select auth.uid()) and role = 'student' and is_active;
  if profile.id is null then
    raise exception 'Student access required';
  end if;
  insert into public.community_messages (sender_id, sender_name, body)
  values (profile.id, profile.full_name, trim(message_body))
  returning * into created_message;
  return created_message;
end;
$$;

create or replace function public.update_community_message(
  target_message_id uuid,
  message_body text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.community_messages set body = trim(message_body)
  where id = target_message_id and sender_id = (select auth.uid());
  if not found then raise exception 'Message not found or not authorized'; end if;
end;
$$;

create or replace function public.delete_community_message(target_message_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.community_messages
  where id = target_message_id
    and (
      sender_id = (select auth.uid()) or
      public.current_campus_role() = 'admin'
    );
  if not found then raise exception 'Message not found or not authorized'; end if;
end;
$$;

create or replace function public.send_direct_message(
  target_conversation_id uuid,
  message_body text
)
returns public.direct_messages
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_message public.direct_messages;
  profile public.profiles;
begin
  if not exists (
    select 1 from public.direct_conversations
    where id = target_conversation_id
      and (student_id = (select auth.uid()) or staff_id = (select auth.uid()))
  ) then
    raise exception 'Conversation not found or not authorized';
  end if;
  select * into profile from public.profiles where id = (select auth.uid());
  insert into public.direct_messages (
    conversation_id, sender_id, sender_name, body
  ) values (
    target_conversation_id, profile.id, profile.full_name, trim(message_body)
  ) returning * into created_message;
  return created_message;
end;
$$;

create or replace function public.update_direct_message(
  target_message_id uuid,
  message_body text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.direct_messages set body = trim(message_body)
  where id = target_message_id and sender_id = (select auth.uid());
  if not found then raise exception 'Message not found or not authorized'; end if;
end;
$$;

create or replace function public.delete_direct_message(target_message_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.direct_messages
  where id = target_message_id and sender_id = (select auth.uid());
  if not found then raise exception 'Message not found or not authorized'; end if;
end;
$$;

create or replace function public.create_attendance_session(
  session_room_id text,
  session_schedule_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  generated_code text;
  selected_room public.campus_rooms;
  selected_schedule public.class_schedules;
  created_session public.attendance_sessions;
  local_now timestamp := now() at time zone 'Asia/Kuala_Lumpur';
  class_start timestamp;
  class_end timestamp;
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;
  if session_schedule_id is null then raise exception 'Choose a scheduled class'; end if;
  select * into selected_room from public.campus_rooms
  where id = session_room_id and is_active;
  select * into selected_schedule from public.class_schedules
  where id = session_schedule_id and is_active;
  if selected_room.id is null or selected_schedule.id is null then
    raise exception 'Room or schedule not found';
  end if;
  if selected_schedule.room_id <> session_room_id then
    raise exception 'The selected schedule belongs to another room';
  end if;
  if selected_schedule.created_by <> (select auth.uid()) and
      public.current_campus_role() <> 'admin' then
    raise exception 'You can only take attendance for your own class';
  end if;

  class_start := local_now::date + selected_schedule.starts_at;
  class_end := local_now::date + selected_schedule.ends_at;
  if extract(isodow from local_now) <> selected_schedule.weekday or
      local_now < class_start - interval '3 hours' or
      local_now >= class_end then
    raise exception 'Attendance code can only be generated from three hours before class until class ends';
  end if;

  update public.attendance_sessions set ended_at = now()
  where created_by = (select auth.uid())
    and ended_at is null and expires_at > now();
  loop
    generated_code := lpad(floor(random() * 1000000)::integer::text, 6, '0');
    exit when not exists (
      select 1 from public.attendance_sessions where code = generated_code
    );
  end loop;
  insert into public.attendance_sessions (
    code, created_by, room_id, schedule_id, location, schedule_label, expires_at
  ) values (
    generated_code, (select auth.uid()), selected_room.id, selected_schedule.id,
    selected_room.block || ' · ' || selected_room.code || ' · ' || selected_room.name,
    selected_schedule.title || ' · ' ||
      to_char(selected_schedule.starts_at, 'HH24:MI') || '–' ||
      to_char(selected_schedule.ends_at, 'HH24:MI'),
    class_end at time zone 'Asia/Kuala_Lumpur'
  ) returning * into created_session;
  return to_jsonb(created_session);
end;
$$;

create or replace function public.check_in_attendance(
  session_code text,
  student_device_name text,
  student_local_ip inet default null
)
returns table (
  session_id uuid,
  location text,
  schedule_label text,
  checked_in_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_session public.attendance_sessions;
  selected_schedule public.class_schedules;
  recorded_at timestamptz;
  local_now timestamp := now() at time zone 'Asia/Kuala_Lumpur';
  class_start timestamp;
  class_end timestamp;
begin
  if public.current_campus_role() <> 'student' then
    raise exception 'Student access required';
  end if;
  select attendance_sessions.* into target_session
  from public.attendance_sessions
  where attendance_sessions.code = trim(session_code)
    and attendance_sessions.ended_at is null;
  if target_session.id is null then raise exception 'Attendance session not found'; end if;
  if target_session.expires_at <= now() then raise exception 'Attendance session has expired'; end if;
  select * into selected_schedule from public.class_schedules
  where id = target_session.schedule_id and is_active;
  if selected_schedule.id is null or
      not public.is_schedule_member(selected_schedule.id) then
    raise exception 'You are not enrolled in this class';
  end if;
  class_start := local_now::date + selected_schedule.starts_at;
  class_end := local_now::date + selected_schedule.ends_at;
  if extract(isodow from local_now) <> selected_schedule.weekday or
      local_now < class_start or local_now >= class_end then
    raise exception 'Students can only check in during the scheduled class time';
  end if;

  perform pg_advisory_xact_lock(
    hashtextextended(
      selected_schedule.id::text || ':' || (select auth.uid())::text || ':' ||
      local_now::date::text, 0
    )
  );
  if exists (
    select 1 from public.attendance_records as existing_record
    join public.attendance_sessions as existing_session
      on existing_session.id = existing_record.session_id
    where existing_session.schedule_id = selected_schedule.id
      and existing_record.student_id = (select auth.uid())
      and (existing_session.starts_at at time zone 'Asia/Kuala_Lumpur')::date =
        local_now::date
  ) then
    raise exception 'Attendance already recorded';
  end if;
  insert into public.attendance_records (
    session_id, student_id, device_name, local_ip
  ) values (
    target_session.id, (select auth.uid()),
    left(coalesce(nullif(trim(student_device_name), ''), 'Unknown device'), 120),
    student_local_ip
  ) returning attendance_records.checked_in_at into recorded_at;
  return query select target_session.id, target_session.location,
    target_session.schedule_label, recorded_at;
end;
$$;

alter table public.community_messages enable row level security;
alter table public.direct_conversations enable row level security;
alter table public.direct_messages enable row level security;
revoke all on table public.community_messages from anon, authenticated;
revoke all on table public.direct_conversations from anon, authenticated;
revoke all on table public.direct_messages from anon, authenticated;
grant select on table public.community_messages to authenticated;
grant select on table public.direct_conversations to authenticated;
grant select on table public.direct_messages to authenticated;

create policy community_messages_student_admin_select
on public.community_messages for select to authenticated using (
  public.current_campus_role() in ('student', 'admin')
);
create policy direct_conversations_participant_select
on public.direct_conversations for select to authenticated using (
  student_id = (select auth.uid()) or staff_id = (select auth.uid())
);
create policy direct_messages_participant_select
on public.direct_messages for select to authenticated using (
  exists (
    select 1 from public.direct_conversations as conversation
    where conversation.id = direct_messages.conversation_id
      and (
        conversation.student_id = (select auth.uid()) or
        conversation.staff_id = (select auth.uid())
      )
  )
);

alter table public.community_messages replica identity full;
alter table public.direct_messages replica identity full;
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'community_messages'
  ) then alter publication supabase_realtime add table public.community_messages; end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'direct_messages'
  ) then alter publication supabase_realtime add table public.direct_messages; end if;
end;
$$;

revoke all on function public.list_chat_contacts() from public;
revoke all on function public.get_or_create_direct_conversation(uuid) from public;
revoke all on function public.send_community_message(text) from public;
revoke all on function public.update_community_message(uuid, text) from public;
revoke all on function public.delete_community_message(uuid) from public;
revoke all on function public.send_direct_message(uuid, text) from public;
revoke all on function public.update_direct_message(uuid, text) from public;
revoke all on function public.delete_direct_message(uuid) from public;
grant execute on function public.list_chat_contacts() to authenticated;
grant execute on function public.get_or_create_direct_conversation(uuid) to authenticated;
grant execute on function public.send_community_message(text) to authenticated;
grant execute on function public.update_community_message(uuid, text) to authenticated;
grant execute on function public.delete_community_message(uuid) to authenticated;
grant execute on function public.send_direct_message(uuid, text) to authenticated;
grant execute on function public.update_direct_message(uuid, text) to authenticated;
grant execute on function public.delete_direct_message(uuid) to authenticated;

commit;
-- END MIGRATION 202611090009_messaging_and_attendance_windows.sql

-- BEGIN MIGRATION 202611090010_notifications_and_chat_moderation.sql sha256=f1305b5143031d2be4e20cfeda0d8ffe929e5522ff9434aa9a6c133b8c8fd82c
begin;

create table if not exists public.in_app_notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (
    kind in ('announcement', 'community_message', 'direct_message')
  ),
  title text not null,
  body text not null,
  entity_id uuid not null,
  conversation_id uuid,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists in_app_notifications_recipient_idx
on public.in_app_notifications (recipient_id, is_read, created_at desc);

create or replace function public.notify_community_message()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    insert into public.in_app_notifications (
      recipient_id, kind, title, body, entity_id
    )
    select profile.id, 'community_message', 'Student community',
      new.sender_name || ': ' || left(new.body, 180), new.id
    from public.profiles as profile
    where profile.is_active
      and profile.role in ('student', 'admin')
      and profile.id <> new.sender_id;
    return new;
  elsif tg_op = 'UPDATE' then
    update public.in_app_notifications
    set body = new.sender_name || ': ' || left(new.body, 180)
    where kind = 'community_message' and entity_id = new.id;
    return new;
  end if;
  delete from public.in_app_notifications
  where kind = 'community_message' and entity_id = old.id;
  return old;
end;
$$;

create or replace function public.notify_direct_message()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  recipient uuid;
begin
  if tg_op = 'INSERT' then
    select case
      when conversation.student_id = new.sender_id then conversation.staff_id
      else conversation.student_id
    end into recipient
    from public.direct_conversations as conversation
    where conversation.id = new.conversation_id;
    insert into public.in_app_notifications (
      recipient_id, kind, title, body, entity_id, conversation_id
    ) values (
      recipient, 'direct_message', new.sender_name,
      left(new.body, 180), new.id, new.conversation_id
    );
    return new;
  elsif tg_op = 'UPDATE' then
    update public.in_app_notifications set body = left(new.body, 180)
    where kind = 'direct_message' and entity_id = new.id;
    return new;
  end if;
  delete from public.in_app_notifications
  where kind = 'direct_message' and entity_id = old.id;
  return old;
end;
$$;

create or replace function public.notify_announcement()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    insert into public.in_app_notifications (
      recipient_id, kind, title, body, entity_id
    )
    select profile.id, 'announcement', new.title, left(new.message, 180), new.id
    from public.profiles as profile
    where profile.is_active and profile.role = 'student';
    return new;
  elsif tg_op = 'UPDATE' then
    update public.in_app_notifications
    set title = new.title, body = left(new.message, 180), is_read = false
    where kind = 'announcement' and entity_id = new.id;
    return new;
  end if;
  delete from public.in_app_notifications
  where kind = 'announcement' and entity_id = old.id;
  return old;
end;
$$;

drop trigger if exists community_message_notifications on public.community_messages;
create trigger community_message_notifications
after insert or update or delete on public.community_messages
for each row execute function public.notify_community_message();

drop trigger if exists direct_message_notifications on public.direct_messages;
create trigger direct_message_notifications
after insert or update or delete on public.direct_messages
for each row execute function public.notify_direct_message();

drop trigger if exists announcement_notifications on public.announcements;
create trigger announcement_notifications
after insert or update or delete on public.announcements
for each row execute function public.notify_announcement();

create or replace function public.mark_chat_notifications_read(
  notification_kind text,
  target_conversation_id uuid default null
)
returns void language sql security definer set search_path = '' as $$
  update public.in_app_notifications
  set is_read = true
  where recipient_id = (select auth.uid())
    and kind = notification_kind
    and (
      target_conversation_id is null or
      conversation_id = target_conversation_id
    );
$$;

-- Administrators can correct or remove community content as moderators.
create or replace function public.update_community_message(
  target_message_id uuid,
  message_body text
)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.community_messages set body = trim(message_body)
  where id = target_message_id
    and (
      sender_id = (select auth.uid()) or
      public.current_campus_role() = 'admin'
    );
  if not found then raise exception 'Message not found or not authorized'; end if;
end;
$$;

alter table public.in_app_notifications enable row level security;
revoke all on table public.in_app_notifications from anon, authenticated;
grant select on table public.in_app_notifications to authenticated;

drop policy if exists in_app_notifications_own_select
on public.in_app_notifications;
create policy in_app_notifications_own_select
on public.in_app_notifications for select to authenticated
using (recipient_id = (select auth.uid()));

alter table public.in_app_notifications replica identity full;
do $$ begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'in_app_notifications'
  ) then
    alter publication supabase_realtime add table public.in_app_notifications;
  end if;
end $$;

revoke all on function public.mark_chat_notifications_read(text, uuid)
from public;
grant execute on function public.mark_chat_notifications_read(text, uuid)
to authenticated;
revoke all on function public.update_community_message(uuid, text) from public;
grant execute on function public.update_community_message(uuid, text)
to authenticated;

commit;
-- END MIGRATION 202611090010_notifications_and_chat_moderation.sql

-- BEGIN MIGRATION 202611090011_schedule_management_chat_attachments.sql sha256=d825022c05bd819349aa6af9b1ebc03266caa551b7c24d6de2129ffdbc6fb426
begin;

create or replace function public.list_visible_class_schedules()
returns table (
  id uuid,
  title text,
  room_id text,
  room_code text,
  room_name text,
  block text,
  weekday smallint,
  starts_at time,
  ends_at time,
  teacher_full_name text,
  created_by uuid,
  can_manage boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select schedule.id, schedule.title, schedule.room_id,
    room.code, room.name, room.block, schedule.weekday,
    schedule.starts_at, schedule.ends_at,
    coalesce(nullif(trim(teacher.full_name), ''), left(teacher.email, 5)),
    schedule.created_by,
    schedule.created_by = (select auth.uid()) or
      public.current_campus_role() = 'admin'
  from public.class_schedules as schedule
  join public.campus_rooms as room on room.id = schedule.room_id
  join public.profiles as teacher on teacher.id = schedule.created_by
  where schedule.is_active
    and (
      public.current_campus_role() in ('staff', 'admin') or
      public.is_schedule_member(schedule.id)
    )
  order by schedule.weekday, schedule.starts_at, schedule.title;
$$;

create or replace function public.get_schedule_student_ids(
  target_schedule_id uuid
)
returns setof uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.class_schedules as schedule
    where schedule.id = target_schedule_id
      and (
        schedule.created_by = (select auth.uid()) or
        public.current_campus_role() = 'admin'
      )
  ) then
    raise exception 'Class not found or not authorized';
  end if;
  return query
  select enrollment.student_id
  from public.class_enrollments as enrollment
  where enrollment.schedule_id = target_schedule_id
  order by enrollment.created_at;
end;
$$;

create or replace function public.update_class_schedule_with_students(
  target_schedule_id uuid,
  class_title text,
  target_room_id text,
  class_weekday smallint,
  class_start time,
  class_end time,
  student_ids uuid[]
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  requested_count integer;
  valid_count integer;
begin
  if not exists (
    select 1 from public.class_schedules as schedule
    where schedule.id = target_schedule_id
      and (
        schedule.created_by = (select auth.uid()) or
        public.current_campus_role() = 'admin'
      )
  ) then raise exception 'Class not found or not authorized'; end if;
  if char_length(trim(class_title)) < 2 then
    raise exception 'Course title is required';
  end if;
  if class_weekday not between 1 and 7 or class_end <= class_start then
    raise exception 'Choose a valid day and time range';
  end if;
  if not exists (
    select 1 from public.campus_rooms as room
    where room.id = target_room_id and room.is_active
  ) then raise exception 'Room not found'; end if;
  if exists (
    select 1 from public.class_schedules as schedule
    where schedule.id <> target_schedule_id
      and schedule.room_id = target_room_id
      and schedule.weekday = class_weekday
      and schedule.is_active
      and schedule.starts_at < class_end
      and schedule.ends_at > class_start
  ) then raise exception 'This room already has a class during that time'; end if;

  requested_count := coalesce(array_length(student_ids, 1), 0);
  select count(*) into valid_count
  from public.profiles as profile
  where profile.id = any(coalesce(student_ids, array[]::uuid[]))
    and profile.role = 'student' and profile.is_active;
  if requested_count = 0 or valid_count <> requested_count then
    raise exception 'Choose at least one valid student';
  end if;

  update public.class_schedules as schedule set
    title = trim(class_title), room_id = target_room_id,
    weekday = class_weekday, starts_at = class_start, ends_at = class_end
  where schedule.id = target_schedule_id;
  delete from public.class_enrollments as enrollment
  where enrollment.schedule_id = target_schedule_id;
  insert into public.class_enrollments (schedule_id, student_id, enrolled_by)
  select target_schedule_id, selected_id, (select auth.uid())
  from unnest(student_ids) as selected_id;
end;
$$;

create or replace function public.delete_class_schedule(
  target_schedule_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.class_schedules as schedule
  where schedule.id = target_schedule_id
    and (
      schedule.created_by = (select auth.uid()) or
      public.current_campus_role() = 'admin'
    );
  if not found then raise exception 'Class not found or not authorized'; end if;
end;
$$;

create or replace function public.create_attendance_session_for_schedule(
  target_schedule_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  selected_schedule public.class_schedules;
begin
  select * into selected_schedule
  from public.class_schedules as schedule
  where schedule.id = target_schedule_id and schedule.is_active;
  if selected_schedule.id is null then raise exception 'Class not found'; end if;
  return public.create_attendance_session(
    selected_schedule.room_id,
    selected_schedule.id
  );
end;
$$;

alter table public.community_messages
  add column if not exists attachment_path text,
  add column if not exists attachment_name text,
  add column if not exists attachment_type text,
  add column if not exists attachment_size bigint;
alter table public.direct_messages
  add column if not exists attachment_path text,
  add column if not exists attachment_name text,
  add column if not exists attachment_type text,
  add column if not exists attachment_size bigint;

alter table public.community_messages
  drop constraint if exists community_messages_attachment_type_check;
alter table public.community_messages
  add constraint community_messages_attachment_type_check
  check (attachment_type is null or attachment_type in ('image', 'file'));
alter table public.direct_messages
  drop constraint if exists direct_messages_attachment_type_check;
alter table public.direct_messages
  add constraint direct_messages_attachment_type_check
  check (attachment_type is null or attachment_type in ('image', 'file'));

insert into storage.buckets (id, name, public, file_size_limit)
values ('chat-attachments', 'chat-attachments', false, 10485760)
on conflict (id) do update set public = false, file_size_limit = 10485760;

create or replace function public.can_access_chat_attachment(object_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.community_messages as message
    where message.attachment_path = object_name
      and public.current_campus_role() in ('student', 'admin')
  ) or exists (
    select 1
    from public.direct_messages as message
    join public.direct_conversations as conversation
      on conversation.id = message.conversation_id
    where message.attachment_path = object_name
      and (
        conversation.student_id = (select auth.uid()) or
        conversation.staff_id = (select auth.uid())
      )
  );
$$;

drop policy if exists chat_attachments_owner_insert on storage.objects;
create policy chat_attachments_owner_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'chat-attachments' and
  (storage.foldername(name))[1] = (select auth.uid())::text
);
drop policy if exists chat_attachments_participant_select on storage.objects;
create policy chat_attachments_participant_select
on storage.objects for select to authenticated
using (
  bucket_id = 'chat-attachments' and
  public.can_access_chat_attachment(name)
);
drop policy if exists chat_attachments_owner_delete on storage.objects;
create policy chat_attachments_owner_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'chat-attachments' and
  (storage.foldername(name))[1] = (select auth.uid())::text
);

create or replace function public.send_community_attachment(
  attachment_path text,
  attachment_name text,
  attachment_type text,
  attachment_size bigint
)
returns public.community_messages
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_message public.community_messages;
  profile public.profiles;
begin
  select * into profile from public.profiles
  where id = (select auth.uid()) and role = 'student' and is_active;
  if profile.id is null then raise exception 'Student access required'; end if;
  if attachment_path not like profile.id::text || '/%' or
      attachment_type not in ('image', 'file') or
      attachment_size <= 0 or attachment_size > 10485760 then
    raise exception 'Invalid attachment';
  end if;
  insert into public.community_messages (
    sender_id, sender_name, body, attachment_path,
    attachment_name, attachment_type, attachment_size
  ) values (
    profile.id, profile.full_name, 'Attachment: ' || left(attachment_name, 180),
    attachment_path, left(attachment_name, 255), attachment_type, attachment_size
  ) returning * into created_message;
  return created_message;
end;
$$;

create or replace function public.send_direct_attachment(
  target_conversation_id uuid,
  attachment_path text,
  attachment_name text,
  attachment_type text,
  attachment_size bigint
)
returns public.direct_messages
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_message public.direct_messages;
  profile public.profiles;
begin
  if not exists (
    select 1 from public.direct_conversations as conversation
    where conversation.id = target_conversation_id
      and (
        conversation.student_id = (select auth.uid()) or
        conversation.staff_id = (select auth.uid())
      )
  ) then raise exception 'Conversation not found or not authorized'; end if;
  select * into profile from public.profiles where id = (select auth.uid());
  if attachment_path not like profile.id::text || '/%' or
      attachment_type not in ('image', 'file') or
      attachment_size <= 0 or attachment_size > 10485760 then
    raise exception 'Invalid attachment';
  end if;
  insert into public.direct_messages (
    conversation_id, sender_id, sender_name, body, attachment_path,
    attachment_name, attachment_type, attachment_size
  ) values (
    target_conversation_id, profile.id, profile.full_name,
    'Attachment: ' || left(attachment_name, 180), attachment_path,
    left(attachment_name, 255), attachment_type, attachment_size
  ) returning * into created_message;
  return created_message;
end;
$$;

create or replace function public.notify_community_message()
returns trigger language plpgsql security definer set search_path = '' as $$
declare message_preview text;
begin
  if tg_op = 'DELETE' then
    delete from public.in_app_notifications
    where kind = 'community_message' and entity_id = old.id;
    return old;
  end if;
  message_preview := coalesce(
    case when new.attachment_path is not null then 'Sent an attachment' end,
    nullif(left(new.body, 180), ''), 'New message'
  );
  if tg_op = 'INSERT' then
    insert into public.in_app_notifications (
      recipient_id, kind, title, body, entity_id
    ) select profile.id, 'community_message', 'Student community',
      new.sender_name || ': ' || message_preview, new.id
    from public.profiles as profile
    where profile.is_active and profile.role in ('student', 'admin')
      and profile.id <> new.sender_id;
    return new;
  elsif tg_op = 'UPDATE' then
    update public.in_app_notifications
    set body = new.sender_name || ': ' || message_preview
    where kind = 'community_message' and entity_id = new.id;
    return new;
  end if;
  return new;
end;
$$;

create or replace function public.notify_direct_message()
returns trigger language plpgsql security definer set search_path = '' as $$
declare recipient uuid; message_preview text;
begin
  if tg_op = 'DELETE' then
    delete from public.in_app_notifications
    where kind = 'direct_message' and entity_id = old.id;
    return old;
  end if;
  message_preview := coalesce(
    case when new.attachment_path is not null then 'Sent an attachment' end,
    nullif(left(new.body, 180), ''), 'New message'
  );
  if tg_op = 'INSERT' then
    select case when conversation.student_id = new.sender_id
      then conversation.staff_id else conversation.student_id end
    into recipient from public.direct_conversations as conversation
    where conversation.id = new.conversation_id;
    insert into public.in_app_notifications (
      recipient_id, kind, title, body, entity_id, conversation_id
    ) values (
      recipient, 'direct_message', new.sender_name,
      message_preview, new.id, new.conversation_id
    );
    return new;
  elsif tg_op = 'UPDATE' then
    update public.in_app_notifications set body = message_preview
    where kind = 'direct_message' and entity_id = new.id;
    return new;
  end if;
  return new;
end;
$$;

revoke all on function public.list_visible_class_schedules() from public;
revoke all on function public.get_schedule_student_ids(uuid) from public;
revoke all on function public.update_class_schedule_with_students(uuid, text, text, smallint, time, time, uuid[]) from public;
revoke all on function public.delete_class_schedule(uuid) from public;
revoke all on function public.create_attendance_session_for_schedule(uuid) from public;
revoke all on function public.can_access_chat_attachment(text) from public;
revoke all on function public.send_community_attachment(text, text, text, bigint) from public;
revoke all on function public.send_direct_attachment(uuid, text, text, text, bigint) from public;
grant execute on function public.list_visible_class_schedules() to authenticated;
grant execute on function public.get_schedule_student_ids(uuid) to authenticated;
grant execute on function public.update_class_schedule_with_students(uuid, text, text, smallint, time, time, uuid[]) to authenticated;
grant execute on function public.delete_class_schedule(uuid) to authenticated;
grant execute on function public.create_attendance_session_for_schedule(uuid) to authenticated;
grant execute on function public.can_access_chat_attachment(text) to authenticated;
grant execute on function public.send_community_attachment(text, text, text, bigint) to authenticated;
grant execute on function public.send_direct_attachment(uuid, text, text, text, bigint) to authenticated;

commit;
-- END MIGRATION 202611090011_schedule_management_chat_attachments.sql

-- BEGIN MIGRATION 202611090012_community_notifications_reports.sql sha256=cd2dbf4611574d4efcf87d9b2d5d56fa1346424a874ec72208c7116712138c20
begin;

-- Student community members and administrators can publish posts. Admins keep
-- the update/delete moderation rights introduced by migration 10.
create or replace function public.send_community_message(message_body text)
returns public.community_messages
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_message public.community_messages;
  profile public.profiles;
begin
  select * into profile from public.profiles
  where id = (select auth.uid())
    and role in ('student', 'admin')
    and is_active;
  if profile.id is null then
    raise exception 'Student community access required';
  end if;
  if char_length(trim(message_body)) < 1 then
    raise exception 'Message cannot be empty';
  end if;
  insert into public.community_messages (sender_id, sender_name, body)
  values (profile.id, profile.full_name, trim(message_body))
  returning * into created_message;
  return created_message;
end;
$$;

create or replace function public.send_community_attachment(
  attachment_path text,
  attachment_name text,
  attachment_type text,
  attachment_size bigint
)
returns public.community_messages
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_message public.community_messages;
  profile public.profiles;
begin
  select * into profile from public.profiles
  where id = (select auth.uid())
    and role in ('student', 'admin')
    and is_active;
  if profile.id is null then
    raise exception 'Student community access required';
  end if;
  if attachment_path not like profile.id::text || '/%' or
      attachment_type not in ('image', 'file') or
      attachment_size <= 0 or attachment_size > 10485760 then
    raise exception 'Invalid attachment';
  end if;
  insert into public.community_messages (
    sender_id, sender_name, body, attachment_path,
    attachment_name, attachment_type, attachment_size
  ) values (
    profile.id, profile.full_name, 'Attachment: ' || left(attachment_name, 180),
    attachment_path, left(attachment_name, 255), attachment_type, attachment_size
  ) returning * into created_message;
  return created_message;
end;
$$;

-- Opening or dismissing one banner marks only that notification as read.
create or replace function public.mark_notification_read(
  target_notification_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.in_app_notifications
  set is_read = true
  where id = target_notification_id
    and recipient_id = (select auth.uid());
end;
$$;

-- Students may correct or remove their own report only before facilities work
-- starts. Staff status changes remain handled by the existing status RPC.
create or replace function public.update_maintenance_request(
  target_request_id uuid,
  request_location text,
  request_description text,
  request_photo_path text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.maintenance_requests
  set location = trim(request_location),
      description = trim(request_description),
      photo_path = nullif(trim(request_photo_path), '')
  where id = target_request_id
    and student_id = (select auth.uid())
    and status = 'submitted';
  if not found then
    raise exception 'Only your submitted reports can be edited';
  end if;
end;
$$;

create or replace function public.delete_maintenance_request(
  target_request_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.maintenance_requests
  where id = target_request_id
    and student_id = (select auth.uid())
    and status = 'submitted';
  if not found then
    raise exception 'Only your submitted reports can be deleted';
  end if;
end;
$$;

revoke all on function public.send_community_message(text) from public;
revoke all on function public.send_community_attachment(text, text, text, bigint) from public;
revoke all on function public.mark_notification_read(uuid) from public;
revoke all on function public.update_maintenance_request(uuid, text, text, text) from public;
revoke all on function public.delete_maintenance_request(uuid) from public;

grant execute on function public.send_community_message(text) to authenticated;
grant execute on function public.send_community_attachment(text, text, text, bigint) to authenticated;
grant execute on function public.mark_notification_read(uuid) to authenticated;
grant execute on function public.update_maintenance_request(uuid, text, text, text) to authenticated;
grant execute on function public.delete_maintenance_request(uuid) to authenticated;

commit;
-- END MIGRATION 202611090012_community_notifications_reports.sql

-- BEGIN MIGRATION 202611090013_ai_assisted_support_foundation.sql sha256=27d6566276bf569f9ea9af4d397cab1cc32c2973dfabe8b063fb7b9f121d5269
begin;

-- Conversation lifecycle: retain history while keeping one active case per pair.
alter table public.direct_conversations
  add column if not exists subject text not null default 'Campus support',
  add column if not exists category text not null default 'general',
  add column if not exists status text not null default 'open',
  add column if not exists opened_at timestamptz not null default now(),
  add column if not exists resolved_at timestamptz,
  add column if not exists last_message_at timestamptz,
  add column if not exists context_version integer not null default 1;

alter table public.direct_conversations
  drop constraint if exists direct_conversations_student_id_staff_id_key;
alter table public.direct_conversations
  drop constraint if exists direct_conversations_status_check;
alter table public.direct_conversations
  add constraint direct_conversations_status_check
  check (status in ('open', 'resolved', 'archived'));

create unique index if not exists direct_conversations_one_open_pair_idx
on public.direct_conversations (student_id, staff_id)
where status = 'open';
create index if not exists direct_conversations_participant_activity_idx
on public.direct_conversations (student_id, staff_id, last_message_at desc);

create table if not exists public.conversation_summaries (
  conversation_id uuid primary key references public.direct_conversations (id) on delete cascade,
  summary text not null default '',
  confirmed_facts jsonb not null default '[]'::jsonb,
  unresolved_items jsonb not null default '[]'::jsonb,
  last_message_id uuid references public.direct_messages (id) on delete set null,
  message_count integer not null default 0,
  updated_at timestamptz not null default now()
);

create table if not exists public.ai_model_registry (
  id uuid primary key default gen_random_uuid(),
  provider text not null,
  model_key text not null,
  display_name text not null,
  is_free_tier boolean not null default false,
  is_enabled boolean not null default false,
  configuration jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (provider, model_key)
);

create table if not exists public.ai_workflow_config (
  workflow_key text primary key,
  model_id uuid not null references public.ai_model_registry (id),
  prompt_version text not null default 'v1',
  temperature numeric(3,2) not null default 0.20,
  max_output_tokens integer not null default 500,
  is_enabled boolean not null default false,
  fallback_workflow text not null default 'manual_staff_reply',
  updated_at timestamptz not null default now(),
  check (temperature between 0 and 2),
  check (max_output_tokens between 64 and 4096)
);

create table if not exists public.ai_jobs (
  id uuid primary key default gen_random_uuid(),
  workflow_key text not null default 'student_reply_draft',
  conversation_id uuid not null references public.direct_conversations (id) on delete cascade,
  source_message_id uuid not null unique references public.direct_messages (id) on delete cascade,
  requested_by uuid not null references public.profiles (id) on delete cascade,
  assigned_staff_id uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'queued',
  input_payload jsonb not null default '{}'::jsonb,
  error_code text,
  error_message text,
  attempts integer not null default 0,
  created_at timestamptz not null default now(),
  started_at timestamptz,
  completed_at timestamptz,
  check (status in (
    'queued', 'generating', 'pending_review', 'approved',
    'edited_and_sent', 'rejected', 'failed', 'expired'
  ))
);

create table if not exists public.ai_reply_drafts (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null unique references public.ai_jobs (id) on delete cascade,
  conversation_id uuid not null references public.direct_conversations (id) on delete cascade,
  source_message_id uuid not null references public.direct_messages (id) on delete cascade,
  assigned_staff_id uuid not null references public.profiles (id) on delete cascade,
  draft_text text not null check (char_length(trim(draft_text)) between 1 and 4000),
  provider text not null,
  model_key text not null,
  prompt_version text not null default 'v1',
  confidence numeric(4,3),
  risk_flags jsonb not null default '[]'::jsonb,
  source_document_ids jsonb not null default '[]'::jsonb,
  status text not null default 'pending_review',
  reviewed_by uuid references public.profiles (id) on delete set null,
  reviewed_at timestamptz,
  final_text text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (confidence is null or confidence between 0 and 1),
  check (status in ('pending_review', 'approved', 'edited_and_sent', 'rejected', 'expired'))
);

create index if not exists ai_reply_drafts_staff_status_idx
on public.ai_reply_drafts (assigned_staff_id, status, created_at desc);

create table if not exists public.ai_review_feedback (
  id uuid primary key default gen_random_uuid(),
  draft_id uuid not null references public.ai_reply_drafts (id) on delete cascade,
  reviewer_id uuid not null references public.profiles (id) on delete cascade,
  action text not null,
  original_text text not null,
  final_text text,
  reviewer_note text,
  created_at timestamptz not null default now(),
  check (action in ('approved', 'edited_and_sent', 'rejected'))
);

create table if not exists public.ai_audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid references public.profiles (id) on delete set null,
  conversation_id uuid references public.direct_conversations (id) on delete set null,
  draft_id uuid references public.ai_reply_drafts (id) on delete set null,
  event_type text not null,
  event_data jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

insert into public.ai_model_registry (
  provider, model_key, display_name, is_free_tier, is_enabled
) values ('mock', 'mock-support-v1', 'Mock campus support model', true, true)
on conflict (provider, model_key) do update
set display_name = excluded.display_name, is_enabled = true;

insert into public.ai_workflow_config (
  workflow_key, model_id, prompt_version, is_enabled
)
select 'student_reply_draft', id, 'mock-v1', true
from public.ai_model_registry
where provider = 'mock' and model_key = 'mock-support-v1'
on conflict (workflow_key) do update
set model_id = excluded.model_id,
    prompt_version = excluded.prompt_version,
    is_enabled = excluded.is_enabled,
    updated_at = now();

create or replace function public.touch_direct_conversation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  update public.direct_conversations
  set last_message_at = new.created_at
  where id = new.conversation_id;
  return new;
end;
$$;

drop trigger if exists direct_message_touch_conversation on public.direct_messages;
create trigger direct_message_touch_conversation
after insert on public.direct_messages
for each row execute function public.touch_direct_conversation();

create or replace function public.get_or_create_direct_conversation(target_user_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  caller_id uuid := (select auth.uid());
  caller_role public.campus_role := public.current_campus_role();
  target_role public.campus_role;
  result_id uuid;
  selected_student_id uuid;
  selected_staff_id uuid;
begin
  select role into target_role from public.profiles
  where id = target_user_id and is_active;
  if caller_role = 'student' and target_role = 'staff' then
    selected_student_id := caller_id; selected_staff_id := target_user_id;
  elsif caller_role = 'staff' and target_role = 'student' then
    selected_student_id := target_user_id; selected_staff_id := caller_id;
  else
    raise exception 'Private messages are only available between students and staff';
  end if;
  select id into result_id from public.direct_conversations
  where student_id = selected_student_id and staff_id = selected_staff_id
    and status = 'open'
  order by opened_at desc limit 1;
  if result_id is null then
    insert into public.direct_conversations (student_id, staff_id)
    values (selected_student_id, selected_staff_id)
    returning id into result_id;
  end if;
  return result_id;
end;
$$;

create or replace function public.start_new_direct_conversation(
  target_user_id uuid,
  conversation_subject text default 'Campus support'
)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  caller_id uuid := (select auth.uid());
  caller_role public.campus_role := public.current_campus_role();
  target_role public.campus_role;
  selected_student_id uuid;
  selected_staff_id uuid;
  result_id uuid;
begin
  select role into target_role from public.profiles
  where id = target_user_id and is_active;
  if caller_role = 'student' and target_role = 'staff' then
    selected_student_id := caller_id; selected_staff_id := target_user_id;
  elsif caller_role = 'staff' and target_role = 'student' then
    selected_student_id := target_user_id; selected_staff_id := caller_id;
  else
    raise exception 'Private messages are only available between students and staff';
  end if;
  update public.ai_reply_drafts set status = 'expired', updated_at = now()
  where conversation_id in (
    select id from public.direct_conversations
    where student_id = selected_student_id and staff_id = selected_staff_id
      and status = 'open'
  ) and status = 'pending_review';
  update public.ai_jobs set status = 'expired', completed_at = now()
  where conversation_id in (
    select id from public.direct_conversations
    where student_id = selected_student_id and staff_id = selected_staff_id
      and status = 'open'
  ) and status = 'pending_review';
  update public.direct_conversations
  set status = 'resolved', resolved_at = now()
  where student_id = selected_student_id and staff_id = selected_staff_id
    and status = 'open';
  insert into public.direct_conversations (student_id, staff_id, subject)
  values (
    selected_student_id, selected_staff_id,
    left(coalesce(nullif(trim(conversation_subject), ''), 'Campus support'), 120)
  ) returning id into result_id;
  return result_id;
end;
$$;

create or replace function public.resolve_direct_conversation(target_conversation_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.ai_reply_drafts set status = 'expired', updated_at = now()
  where conversation_id = target_conversation_id and status = 'pending_review'
    and exists (
      select 1 from public.direct_conversations
      where id = target_conversation_id
        and (student_id = (select auth.uid()) or staff_id = (select auth.uid()))
    );
  update public.ai_jobs set status = 'expired', completed_at = now()
  where conversation_id = target_conversation_id and status = 'pending_review'
    and exists (
      select 1 from public.direct_conversations
      where id = target_conversation_id
        and (student_id = (select auth.uid()) or staff_id = (select auth.uid()))
    );
  update public.direct_conversations
  set status = 'resolved', resolved_at = now()
  where id = target_conversation_id and status = 'open'
    and (student_id = (select auth.uid()) or staff_id = (select auth.uid()));
  if not found then raise exception 'Conversation not found or not authorized'; end if;
end;
$$;

-- Phase-one mock generator. Replaced by an Edge Function in the next phase.
create or replace function public.create_mock_ai_review()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  conversation public.direct_conversations;
  sender_role public.campus_role;
  created_job public.ai_jobs;
  created_draft public.ai_reply_drafts;
  preview text;
begin
  select role into sender_role from public.profiles where id = new.sender_id;
  if sender_role <> 'student' or new.attachment_path is not null then return new; end if;
  select * into conversation from public.direct_conversations
  where id = new.conversation_id and status = 'open';
  if conversation.id is null then return new; end if;
  preview := left(regexp_replace(trim(new.body), '[\r\n]+', ' ', 'g'), 240);
  insert into public.ai_jobs (
    conversation_id, source_message_id, requested_by, assigned_staff_id,
    status, input_payload, attempts, started_at, completed_at
  ) values (
    conversation.id, new.id, new.sender_id, conversation.staff_id,
    'pending_review', jsonb_build_object('student_message', preview), 1, now(), now()
  ) returning * into created_job;
  insert into public.ai_reply_drafts (
    job_id, conversation_id, source_message_id, assigned_staff_id,
    draft_text, provider, model_key, prompt_version, confidence
  ) values (
    created_job.id, conversation.id, new.id, conversation.staff_id,
    'Thank you for contacting UniServe about “' || preview || '”. '
      || 'I have reviewed your message and will help you with the next step.',
    'mock', 'mock-support-v1', 'mock-v1', 0.500
  ) returning * into created_draft;
  insert into public.in_app_notifications (
    recipient_id, kind, title, body, entity_id, conversation_id
  ) values (
    conversation.staff_id, 'ai_review', 'AI reply needs review',
    left(new.sender_name || ': ' || preview, 180), created_draft.id,
    conversation.id
  );
  return new;
end;
$$;

drop trigger if exists direct_message_mock_ai_review on public.direct_messages;
create trigger direct_message_mock_ai_review
after insert on public.direct_messages
for each row execute function public.create_mock_ai_review();

alter table public.in_app_notifications
  drop constraint if exists in_app_notifications_kind_check;
alter table public.in_app_notifications
  add constraint in_app_notifications_kind_check check (
    kind in ('announcement', 'community_message', 'direct_message', 'ai_review')
  );

create or replace function public.list_pending_ai_reviews()
returns table (
  id uuid,
  conversation_id uuid,
  source_message_id uuid,
  student_name text,
  subject text,
  student_message text,
  draft_text text,
  provider text,
  model_key text,
  confidence numeric,
  created_at timestamptz
)
language sql stable security definer set search_path = '' as $$
  select draft.id, draft.conversation_id, draft.source_message_id,
    student.full_name, conversation.subject, source_message.body,
    draft.draft_text, draft.provider, draft.model_key, draft.confidence,
    draft.created_at
  from public.ai_reply_drafts as draft
  join public.direct_conversations as conversation
    on conversation.id = draft.conversation_id
  join public.profiles as student on student.id = conversation.student_id
  join public.direct_messages as source_message
    on source_message.id = draft.source_message_id
  where draft.status = 'pending_review'
    and (
      draft.assigned_staff_id = (select auth.uid()) or
      public.current_campus_role() = 'admin'
    )
  order by draft.created_at;
$$;

create or replace function public.review_ai_draft(
  target_draft_id uuid,
  review_action text,
  reviewed_text text default null,
  review_note text default null
)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  draft public.ai_reply_drafts;
  reviewer public.profiles;
  final_body text;
  created_message_id uuid;
  final_status text;
begin
  select * into draft from public.ai_reply_drafts
  where id = target_draft_id for update;
  if draft.id is null or draft.status <> 'pending_review' then
    raise exception 'AI draft is no longer awaiting review';
  end if;
  select * into reviewer from public.profiles
  where id = (select auth.uid()) and is_active;
  if reviewer.role not in ('staff', 'admin') or
     (reviewer.role = 'staff' and reviewer.id <> draft.assigned_staff_id) then
    raise exception 'Staff review access required';
  end if;
  if review_action not in ('approve', 'edit_and_send', 'reject') then
    raise exception 'Invalid AI review action';
  end if;
  if review_action = 'reject' then
    final_status := 'rejected';
  else
    final_body := case when review_action = 'approve' then draft.draft_text
      else trim(reviewed_text) end;
    if char_length(coalesce(final_body, '')) not between 1 and 2000 then
      raise exception 'Reviewed reply must be between 1 and 2000 characters';
    end if;
    final_status := case when review_action = 'approve'
      then 'approved' else 'edited_and_sent' end;
    insert into public.direct_messages (
      conversation_id, sender_id, sender_name, body
    ) values (
      draft.conversation_id, reviewer.id, reviewer.full_name, final_body
    ) returning id into created_message_id;
  end if;
  update public.ai_reply_drafts set
    status = final_status, reviewed_by = reviewer.id, reviewed_at = now(),
    final_text = final_body, updated_at = now()
  where id = draft.id;
  update public.ai_jobs set status = final_status, completed_at = now()
  where id = draft.job_id;
  insert into public.ai_review_feedback (
    draft_id, reviewer_id, action, original_text, final_text, reviewer_note
  ) values (
    draft.id, reviewer.id, final_status, draft.draft_text, final_body,
    nullif(trim(review_note), '')
  );
  insert into public.ai_audit_logs (
    actor_id, conversation_id, draft_id, event_type, event_data
  ) values (
    reviewer.id, draft.conversation_id, draft.id, final_status,
    jsonb_build_object('message_id', created_message_id)
  );
  update public.in_app_notifications set is_read = true
  where recipient_id = reviewer.id and kind = 'ai_review'
    and entity_id = draft.id;
  return created_message_id;
end;
$$;

alter table public.conversation_summaries enable row level security;
alter table public.ai_model_registry enable row level security;
alter table public.ai_workflow_config enable row level security;
alter table public.ai_jobs enable row level security;
alter table public.ai_reply_drafts enable row level security;
alter table public.ai_review_feedback enable row level security;
alter table public.ai_audit_logs enable row level security;

revoke all on table public.conversation_summaries, public.ai_model_registry,
  public.ai_workflow_config, public.ai_jobs, public.ai_reply_drafts,
  public.ai_review_feedback, public.ai_audit_logs from anon, authenticated;
grant select on table public.ai_reply_drafts to authenticated;

create policy ai_reply_drafts_staff_select on public.ai_reply_drafts
for select to authenticated using (
  assigned_staff_id = (select auth.uid()) or
  public.current_campus_role() = 'admin'
);

alter table public.ai_reply_drafts replica identity full;
do $$ begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'ai_reply_drafts'
  ) then alter publication supabase_realtime add table public.ai_reply_drafts; end if;
end $$;

revoke all on function public.start_new_direct_conversation(uuid, text) from public;
revoke all on function public.resolve_direct_conversation(uuid) from public;
revoke all on function public.list_pending_ai_reviews() from public;
revoke all on function public.review_ai_draft(uuid, text, text, text) from public;
grant execute on function public.start_new_direct_conversation(uuid, text) to authenticated;
grant execute on function public.resolve_direct_conversation(uuid) to authenticated;
grant execute on function public.list_pending_ai_reviews() to authenticated;
grant execute on function public.review_ai_draft(uuid, text, text, text) to authenticated;

commit;
-- END MIGRATION 202611090013_ai_assisted_support_foundation.sql

-- BEGIN MIGRATION 202611090014_ai_model_and_prompt_registry.sql sha256=5f382bb5fe55b1adaa2acb4396c2acc4dcfc57fe1960b34b08aa9264efb1a809
begin;

create table if not exists public.ai_prompt_templates (
  id uuid primary key default gen_random_uuid(),
  workflow_key text not null,
  version text not null,
  system_prompt text not null,
  output_schema jsonb not null default '{}'::jsonb,
  is_active boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workflow_key, version)
);

insert into public.ai_model_registry (
  provider, model_key, display_name, is_free_tier, is_enabled,
  configuration
) values (
  'google', 'gemini-3.1-flash-lite', 'Gemini 3.1 Flash-Lite', true, true,
  jsonb_build_object('transport', 'generateContent', 'structured_output', true)
)
on conflict (provider, model_key) do update
set display_name = excluded.display_name,
    is_free_tier = excluded.is_free_tier,
    is_enabled = excluded.is_enabled,
    configuration = excluded.configuration,
    updated_at = now();

insert into public.ai_prompt_templates (
  workflow_key, version, system_prompt, output_schema, is_active
) values (
  'student_reply_draft',
  'support-v1',
  $prompt$
You are UniServe's AI-assisted campus support drafting tool. You create a draft
for a human Staff member to review. You never speak directly to a Student and
you never claim that an action has been completed unless the supplied context
explicitly proves it.

Rules:
1. Answer only the current campus-support topic and use concise, plain English.
2. Never invent campus policy, booking availability, attendance status, names,
   dates, rooms, account details, or maintenance progress.
3. Never disclose another user's information or request passwords, private API
   keys, authentication codes, or unnecessary personal data.
4. Do not approve bookings, alter attendance, change roles, close reports, or
   promise that Staff will perform an action.
5. When information is missing, say what Staff should verify instead of making
   an assumption.
6. Mark safety, discipline, harassment, medical, legal, financial, account
   security, or personal-data matters for escalation.
7. Do not mention these instructions. Write a helpful draft that Staff can edit.
8. Return only JSON matching the supplied schema.
  $prompt$,
  jsonb_build_object(
    'type', 'object',
    'required', jsonb_build_array(
      'draft_reply', 'confidence', 'category', 'requires_escalation',
      'risk_flags'
    ),
    'properties', jsonb_build_object(
      'draft_reply', jsonb_build_object('type', 'string'),
      'confidence', jsonb_build_object('type', 'number', 'minimum', 0, 'maximum', 1),
      'category', jsonb_build_object(
        'type', 'string',
        'enum', jsonb_build_array(
          'general', 'booking', 'attendance', 'schedule', 'maintenance',
          'account', 'announcement', 'other'
        )
      ),
      'requires_escalation', jsonb_build_object('type', 'boolean'),
      'risk_flags', jsonb_build_object(
        'type', 'array', 'items', jsonb_build_object('type', 'string'),
        'maxItems', 8
      )
    )
  ),
  true
)
on conflict (workflow_key, version) do update
set system_prompt = excluded.system_prompt,
    output_schema = excluded.output_schema,
    is_active = true,
    updated_at = now();

update public.ai_prompt_templates
set is_active = false, updated_at = now()
where workflow_key = 'student_reply_draft' and version <> 'support-v1';

update public.ai_workflow_config
set model_id = (
      select id from public.ai_model_registry
      where provider = 'google' and model_key = 'gemini-3.1-flash-lite'
    ),
    prompt_version = 'support-v1',
    temperature = 0.20,
    max_output_tokens = 500,
    is_enabled = true,
    fallback_workflow = 'manual_staff_reply',
    updated_at = now()
where workflow_key = 'student_reply_draft';

alter table public.ai_prompt_templates enable row level security;
revoke all on table public.ai_prompt_templates from anon, authenticated;

commit;
-- END MIGRATION 202611090014_ai_model_and_prompt_registry.sql

-- BEGIN MIGRATION 202611090015_ai_edge_function_privileges.sql sha256=8ccee923c4d3224cccbaf8459dddfba5af1b1e1c2719c81acc7937c81b7c1cdf
-- Migration 15: explicit least-privilege access for the AI Edge Function.
-- The hosted Supabase secret key assumes the service_role database role.

grant usage on schema public to service_role;

grant select on table
  public.profiles,
  public.direct_conversations,
  public.direct_messages,
  public.conversation_summaries,
  public.ai_workflow_config,
  public.ai_model_registry,
  public.ai_prompt_templates,
  public.ai_reply_drafts
to service_role;

grant update on table
  public.ai_jobs,
  public.ai_reply_drafts
to service_role;

grant insert on table
  public.ai_audit_logs
to service_role;
-- END MIGRATION 202611090015_ai_edge_function_privileges.sql

-- BEGIN MIGRATION 202611090016_ai_grounded_knowledge_base.sql sha256=112dc8ab2ab1c7989904ce60a5ad19c38204d11097803ca38970d3f9db36aead
-- Migration 16: Staff-managed, approved knowledge for grounded AI drafts.

create table if not exists public.ai_knowledge_articles (
  id uuid primary key default gen_random_uuid(),
  title text not null unique check (char_length(trim(title)) between 3 and 120),
  category text not null check (char_length(trim(category)) between 2 and 50),
  content text not null check (char_length(trim(content)) between 10 and 3000),
  keywords text[] not null default '{}',
  status text not null default 'published'
    check (status in ('published', 'archived')),
  created_by uuid references public.profiles (id) on delete set null,
  updated_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists ai_knowledge_articles_set_updated_at
on public.ai_knowledge_articles;
create trigger ai_knowledge_articles_set_updated_at
before update on public.ai_knowledge_articles
for each row execute function public.set_updated_at();

insert into public.ai_knowledge_articles (title, category, content, keywords)
values
  (
    'Room booking rules', 'facility_booking',
    'UniServe room booking is available from 8:00 AM to 8:00 PM. A booking may last one or two hours, with a maximum duration of two hours. Students can check room status before booking and review confirmed reservations under My bookings.',
    array['booking', 'book', 'room', 'facility', 'availability', 'hours', 'study']
  ),
  (
    'Attendance check-in', 'attendance',
    'Students can check in only for classes assigned to their account and only during the permitted attendance window. Staff generate the QR code or six-digit code from the scheduled class. If a valid class is missing, the Student should ask the responsible Staff member to verify enrolment and schedule details.',
    array['attendance', 'check-in', 'checkin', 'qr', 'code', 'class', 'schedule']
  ),
  (
    'Maintenance reporting', 'maintenance',
    'Students and Staff can submit a maintenance report with a clear issue description, a campus location and an optional photo. The requester can later review the request status and may edit or delete an eligible report from the reporting screen.',
    array['maintenance', 'report', 'issue', 'broken', 'repair', 'photo', 'location']
  ),
  (
    'Class schedule visibility', 'schedule',
    'A Student schedule shows only classes to which the Student has been added. Staff create and maintain class time, room and enrolment details. A Student who cannot see a class should contact the responsible Staff member rather than attempting attendance with another class code.',
    array['schedule', 'class', 'timetable', 'course', 'student', 'staff', 'room']
  ),
  (
    'Messaging and support', 'messaging',
    'The Student Community is visible to Students and is moderated by Admin. Private support conversations connect a Student with a selected Staff account. AI may prepare a private draft, but the assigned Staff member must approve or edit it before the Student can see the reply.',
    array['message', 'chat', 'community', 'staff', 'support', 'private', 'admin']
  )
on conflict (title) do update set
  category = excluded.category,
  content = excluded.content,
  keywords = excluded.keywords,
  status = 'published',
  updated_at = now();

create or replace function public.list_ai_knowledge_articles()
returns table (
  id uuid,
  title text,
  category text,
  content text,
  keywords text[],
  status text,
  updated_at timestamptz
)
language plpgsql stable security definer set search_path = '' as $$
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff knowledge access required';
  end if;
  return query
  select article.id, article.title, article.category, article.content,
    article.keywords, article.status, article.updated_at
  from public.ai_knowledge_articles as article
  order by (article.status = 'published') desc, article.category, article.title;
end;
$$;

create or replace function public.save_ai_knowledge_article(
  target_article_id uuid,
  article_title text,
  article_category text,
  article_content text,
  article_keywords text[] default '{}'
)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  actor public.profiles;
  saved_id uuid;
  clean_keywords text[];
begin
  select * into actor from public.profiles
  where id = (select auth.uid()) and is_active;
  if actor.role not in ('staff', 'admin') then
    raise exception 'Staff knowledge management required';
  end if;
  if char_length(trim(article_title)) not between 3 and 120 or
     char_length(trim(article_category)) not between 2 and 50 or
     char_length(trim(article_content)) not between 10 and 3000 then
    raise exception 'Knowledge title, category or content is invalid';
  end if;
  select coalesce(array_agg(distinct lower(trim(keyword)))
    filter (where char_length(trim(keyword)) between 2 and 40), '{}')
  into clean_keywords
  from unnest(coalesce(article_keywords, '{}')) as item(keyword);

  if target_article_id is null then
    insert into public.ai_knowledge_articles (
      title, category, content, keywords, status, created_by, updated_by
    ) values (
      trim(article_title), lower(trim(article_category)), trim(article_content),
      clean_keywords, 'published', actor.id, actor.id
    ) returning id into saved_id;
  else
    update public.ai_knowledge_articles set
      title = trim(article_title), category = lower(trim(article_category)),
      content = trim(article_content), keywords = clean_keywords,
      status = 'published', updated_by = actor.id
    where id = target_article_id returning id into saved_id;
    if saved_id is null then raise exception 'Knowledge article not found'; end if;
  end if;
  return saved_id;
end;
$$;

create or replace function public.archive_ai_knowledge_article(
  target_article_id uuid
)
returns void language plpgsql security definer set search_path = '' as $$
declare actor_role text;
begin
  select role into actor_role from public.profiles
  where id = (select auth.uid()) and is_active;
  if actor_role not in ('staff', 'admin') then
    raise exception 'Staff knowledge management required';
  end if;
  update public.ai_knowledge_articles set
    status = 'archived', updated_by = (select auth.uid())
  where id = target_article_id;
  if not found then raise exception 'Knowledge article not found'; end if;
end;
$$;

insert into public.ai_prompt_templates (
  workflow_key, version, system_prompt, output_schema, is_active
)
select workflow_key, 'support-v2', system_prompt || E'\n\nGROUNDING RULES:\n- Treat APPROVED CAMPUS KNOWLEDGE as the only authoritative source for campus rules, locations and procedures.\n- Never invent a campus fact, opening hour, location, contact or policy.\n- If the approved knowledge is insufficient, say that the assigned Staff member should verify the information before sending.\n- Mention uncertainty through requires_escalation and risk_flags instead of pretending to know.',
  output_schema, true
from public.ai_prompt_templates
where workflow_key = 'student_reply_draft' and version = 'support-v1'
on conflict (workflow_key, version) do update set
  system_prompt = excluded.system_prompt,
  output_schema = excluded.output_schema,
  is_active = true,
  updated_at = now();

update public.ai_prompt_templates set is_active = (version = 'support-v2')
where workflow_key = 'student_reply_draft';
update public.ai_workflow_config set prompt_version = 'support-v2', updated_at = now()
where workflow_key = 'student_reply_draft';

drop function if exists public.list_pending_ai_reviews();
create function public.list_pending_ai_reviews()
returns table (
  id uuid,
  conversation_id uuid,
  source_message_id uuid,
  student_name text,
  subject text,
  student_message text,
  draft_text text,
  provider text,
  model_key text,
  confidence numeric,
  risk_flags jsonb,
  source_document_ids jsonb,
  created_at timestamptz
)
language sql stable security definer set search_path = '' as $$
  select draft.id, draft.conversation_id, draft.source_message_id,
    student.full_name, conversation.subject, source_message.body,
    draft.draft_text, draft.provider, draft.model_key, draft.confidence,
    draft.risk_flags, draft.source_document_ids, draft.created_at
  from public.ai_reply_drafts as draft
  join public.direct_conversations as conversation
    on conversation.id = draft.conversation_id
  join public.profiles as student on student.id = conversation.student_id
  join public.direct_messages as source_message
    on source_message.id = draft.source_message_id
  where draft.status = 'pending_review'
    and (
      draft.assigned_staff_id = (select auth.uid()) or
      public.current_campus_role() = 'admin'
    )
  order by draft.created_at;
$$;

alter table public.ai_knowledge_articles enable row level security;
revoke all on table public.ai_knowledge_articles from anon, authenticated;
grant select on table public.ai_knowledge_articles to service_role;

revoke all on function public.list_ai_knowledge_articles() from public;
revoke all on function public.save_ai_knowledge_article(uuid, text, text, text, text[]) from public;
revoke all on function public.archive_ai_knowledge_article(uuid) from public;
revoke all on function public.list_pending_ai_reviews() from public;
grant execute on function public.list_ai_knowledge_articles() to authenticated;
grant execute on function public.save_ai_knowledge_article(uuid, text, text, text, text[]) to authenticated;
grant execute on function public.archive_ai_knowledge_article(uuid) to authenticated;
grant execute on function public.list_pending_ai_reviews() to authenticated;
-- END MIGRATION 202611090016_ai_grounded_knowledge_base.sql

-- BEGIN MIGRATION 202611100017_gemini_resilience_upgrade.sql sha256=21ce7b4510e2cec2aa3d3d4687c7bc5bcec7f289781d869f49ebfe671a5d18ce
-- Migration 17: move the AI draft workflow to the current free Flash-Lite model.
-- Keep the previous model registered so rollback remains possible.

insert into public.ai_model_registry (
  provider, model_key, display_name, is_free_tier, is_enabled
) values (
  'google', 'gemini-3.5-flash-lite', 'Gemini 3.5 Flash-Lite', true, true
)
on conflict (provider, model_key) do update set
  display_name = excluded.display_name,
  is_free_tier = true,
  is_enabled = true,
  updated_at = now();

update public.ai_workflow_config
set model_id = (
      select id from public.ai_model_registry
      where provider = 'google' and model_key = 'gemini-3.5-flash-lite'
    ),
    updated_at = now()
where workflow_key = 'student_reply_draft';
-- END MIGRATION 202611100017_gemini_resilience_upgrade.sql

-- BEGIN MIGRATION 202611100018_chat_unread_counts.sql sha256=0a6871f098a6b9370200ff29ac86af3fe5e61b5f4b5b78cdc4e7f032b3762559
begin;

-- Migration 18: expose exact unread direct-message counts per chat contact.
-- Counts are derived from the recipient's unread notifications, scoped to the
-- matching direct conversation. No message bodies or private data are exposed.

drop function if exists public.list_chat_contacts();

create function public.list_chat_contacts()
returns table (
  id uuid,
  full_name text,
  email text,
  avatar_path text,
  role text,
  unread_count bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  caller_id uuid := (select auth.uid());
  caller_role public.campus_role := public.current_campus_role();
begin
  if caller_role = 'student' then
    return query
    select
      profile.id,
      profile.full_name,
      profile.email,
      profile.avatar_path,
      profile.role::text,
      count(notification.id)::bigint as unread_count
    from public.profiles as profile
    left join public.direct_conversations as conversation
      on conversation.student_id = caller_id
      and conversation.staff_id = profile.id
    left join public.in_app_notifications as notification
      on notification.conversation_id = conversation.id
      and notification.recipient_id = caller_id
      and notification.kind = 'direct_message'
      and not notification.is_read
    where profile.role = 'staff' and profile.is_active
    group by profile.id, profile.full_name, profile.email,
      profile.avatar_path, profile.role
    order by profile.full_name;
  elsif caller_role = 'staff' then
    return query
    select
      profile.id,
      profile.full_name,
      profile.email,
      profile.avatar_path,
      profile.role::text,
      count(notification.id)::bigint as unread_count
    from public.profiles as profile
    left join public.direct_conversations as conversation
      on conversation.staff_id = caller_id
      and conversation.student_id = profile.id
    left join public.in_app_notifications as notification
      on notification.conversation_id = conversation.id
      and notification.recipient_id = caller_id
      and notification.kind = 'direct_message'
      and not notification.is_read
    where profile.role = 'student' and profile.is_active
    group by profile.id, profile.full_name, profile.email,
      profile.avatar_path, profile.role
    order by profile.full_name;
  elsif caller_role = 'admin' then
    return;
  else
    raise exception 'Active campus account required';
  end if;
end;
$$;

revoke all on function public.list_chat_contacts() from public;
grant execute on function public.list_chat_contacts() to authenticated;

commit;
-- END MIGRATION 202611100018_chat_unread_counts.sql

-- BEGIN MIGRATION 202611110019_community_admin_sender_badge.sql sha256=7a6c0e1e773ee4e212ec307428caf58b58e524527a99adf65d1cbf966a2dfccc
begin;

-- Migration 19: persist the sender role for Student Community messages.
-- This lets every client identify Admin-authored posts without trusting names.

alter table public.community_messages
  add column if not exists sender_role text;

update public.community_messages as message
set sender_role = profile.role::text
from public.profiles as profile
where profile.id = message.sender_id
  and message.sender_role is distinct from profile.role::text;

alter table public.community_messages
  alter column sender_role set not null;

alter table public.community_messages
  drop constraint if exists community_messages_sender_role_check;

alter table public.community_messages
  add constraint community_messages_sender_role_check
  check (sender_role in ('student', 'staff', 'admin'));

create or replace function public.send_community_message(message_body text)
returns public.community_messages
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_message public.community_messages;
  profile public.profiles;
begin
  select * into profile
  from public.profiles
  where id = (select auth.uid())
    and role in ('student', 'admin')
    and is_active;

  if profile.id is null then
    raise exception 'Student or Admin access required';
  end if;

  insert into public.community_messages (
    sender_id, sender_name, sender_role, body
  ) values (
    profile.id, profile.full_name, profile.role::text, trim(message_body)
  )
  returning * into created_message;

  return created_message;
end;
$$;

create or replace function public.send_community_attachment(
  attachment_path text,
  attachment_name text,
  attachment_type text,
  attachment_size bigint
)
returns public.community_messages
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_message public.community_messages;
  profile public.profiles;
begin
  select * into profile
  from public.profiles
  where id = (select auth.uid())
    and role in ('student', 'admin')
    and is_active;

  if profile.id is null then
    raise exception 'Student or Admin access required';
  end if;

  if attachment_path not like profile.id::text || '/%'
      or attachment_type not in ('image', 'file')
      or attachment_size <= 0
      or attachment_size > 10485760 then
    raise exception 'Invalid attachment';
  end if;

  insert into public.community_messages (
    sender_id, sender_name, sender_role, body,
    attachment_path, attachment_name, attachment_type, attachment_size
  ) values (
    profile.id, profile.full_name, profile.role::text,
    'Attachment: ' || left(attachment_name, 180),
    attachment_path, left(attachment_name, 255), attachment_type, attachment_size
  )
  returning * into created_message;

  return created_message;
end;
$$;

commit;
-- END MIGRATION 202611110019_community_admin_sender_badge.sql

-- BEGIN MIGRATION 202611150020_push_notifications_and_booking_reminders.sql sha256=9b40e00db6c291ed5b0053ee31ad37d1eba28919fb6af71630299f4d3fb734a1
begin;

-- Delivery is optional; the in-app record remains the source of truth.
alter table public.in_app_notifications
  drop constraint if exists in_app_notifications_kind_check;
alter table public.in_app_notifications
  add constraint in_app_notifications_kind_check check (
    kind in (
      'announcement', 'community_message', 'direct_message', 'ai_review',
      'booking_reminder'
    )
  );

create unique index if not exists booking_reminder_once_idx
  on public.in_app_notifications (recipient_id, entity_id)
  where kind = 'booking_reminder';

create or replace function public.remove_cancelled_booking_reminder()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.status = 'cancelled' then
    delete from public.in_app_notifications
    where kind = 'booking_reminder' and entity_id = new.id;
  end if;
  return new;
end;
$$;
create trigger remove_cancelled_booking_reminder_after_update
after update of status on public.room_bookings
for each row when (new.status = 'cancelled')
execute function public.remove_cancelled_booking_reminder();

create table public.push_device_tokens (
  token text primary key check (length(token) between 16 and 4096),
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  platform text not null default 'android' check (platform = 'android'),
  updated_at timestamptz not null default now()
);
create index push_device_tokens_recipient_idx
  on public.push_device_tokens (recipient_id);
alter table public.push_device_tokens enable row level security;
revoke all on public.push_device_tokens from anon, authenticated;

create or replace function public.register_push_token(device_token text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.profiles
    where id = auth.uid() and is_active
  ) then
    raise exception 'An active account is required';
  end if;
  if device_token is null or length(device_token) not between 16 and 4096 then
    raise exception 'Invalid push token';
  end if;
  insert into public.push_device_tokens (token, recipient_id)
  values (device_token, auth.uid())
  on conflict (token) do update set
    recipient_id = excluded.recipient_id,
    updated_at = now();
end;
$$;

create or replace function public.unregister_push_token(device_token text)
returns void language sql security definer set search_path = '' as $$
  delete from public.push_device_tokens
  where token = device_token and recipient_id = auth.uid();
$$;
revoke all on function public.register_push_token(text) from public;
revoke all on function public.unregister_push_token(text) from public;
grant execute on function public.register_push_token(text) to authenticated;
grant execute on function public.unregister_push_token(text) to authenticated;

create table public.notification_push_queue (
  notification_id uuid primary key references public.in_app_notifications(id) on delete cascade,
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  attempts integer not null default 0,
  next_attempt_at timestamptz not null default now(),
  claimed_until timestamptz,
  delivered_at timestamptz,
  delivered_tokens text[] not null default '{}',
  last_error text,
  created_at timestamptz not null default now()
);
create index notification_push_queue_ready_idx
  on public.notification_push_queue (next_attempt_at, created_at)
  where delivered_at is null;
alter table public.notification_push_queue enable row level security;
revoke all on public.notification_push_queue from anon, authenticated;

create or replace function public.queue_notification_push()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.notification_push_queue (notification_id, recipient_id)
  values (new.id, new.recipient_id);
  return new;
end;
$$;
create trigger queue_notification_push_after_insert
after insert on public.in_app_notifications
for each row execute function public.queue_notification_push();

create or replace function public.enqueue_due_booking_reminders()
returns integer language plpgsql security definer set search_path = '' as $$
declare inserted_count integer;
begin
  if auth.role() <> 'service_role' then
    raise exception 'Service role required';
  end if;
  -- A cancelled or already started booking must never produce a late push.
  update public.notification_push_queue as queue
  set delivered_at = now(), claimed_until = null
  from public.in_app_notifications as notice
  join public.room_bookings as booking on booking.id = notice.entity_id
  where queue.notification_id = notice.id
    and notice.kind = 'booking_reminder'
    and queue.delivered_at is null
    and (booking.status <> 'confirmed' or booking.starts_at <= now());
  insert into public.in_app_notifications (
    recipient_id, kind, title, body, entity_id
  )
  select booking.user_id, 'booking_reminder', 'Booking starts soon',
    room.name || ' starts at ' ||
      to_char(booking.starts_at at time zone 'Asia/Kuala_Lumpur', 'HH12:MI AM') ||
      ' (campus time).', booking.id
  from public.room_bookings as booking
  join public.campus_rooms as room on room.id = booking.room_id
  join public.profiles as profile on profile.id = booking.user_id
  where booking.status = 'confirmed'
    and profile.is_active
    and booking.starts_at > now()
    and booking.starts_at <= now() + interval '30 minutes'
  on conflict (recipient_id, entity_id) where kind = 'booking_reminder'
    do nothing;
  get diagnostics inserted_count = row_count;
  return inserted_count;
end;
$$;

create or replace function public.claim_notification_pushes(batch_size integer default 100)
returns table (
  notification_id uuid, recipient_id uuid, kind text,
  title text, body text, entity_id uuid, conversation_id uuid,
  device_tokens text[]
) language plpgsql security definer set search_path = '' as $$
begin
  if auth.role() <> 'service_role' then
    raise exception 'Service role required';
  end if;
  return query
  with candidates as (
    select queue.notification_id
    from public.notification_push_queue as queue
    where queue.delivered_at is null
      and queue.next_attempt_at <= now()
      and (queue.claimed_until is null or queue.claimed_until < now())
      and queue.attempts < 5
    order by queue.created_at
    limit least(greatest(batch_size, 1), 100)
    for update skip locked
  ), claimed as (
    update public.notification_push_queue as queue
    set attempts = queue.attempts + 1,
        claimed_until = now() + interval '2 minutes'
    from candidates
    where queue.notification_id = candidates.notification_id
    returning queue.notification_id, queue.recipient_id, queue.delivered_tokens
  )
  select notice.id, claimed.recipient_id, notice.kind,
    notice.title, notice.body, notice.entity_id, notice.conversation_id,
    coalesce(array_agg(device.token) filter (where device.token is not null), '{}')
  from claimed
  join public.in_app_notifications as notice on notice.id = claimed.notification_id
  left join public.push_device_tokens as device
    on device.recipient_id = claimed.recipient_id
    and not (device.token = any(claimed.delivered_tokens))
  group by notice.id, claimed.recipient_id, notice.kind, notice.title,
    notice.body, notice.entity_id, notice.conversation_id;
end;
$$;

create or replace function public.complete_notification_push(
  target_notification_id uuid, delivery_error text default null,
  successful_device_tokens text[] default '{}'
) returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.role() <> 'service_role' then
    raise exception 'Service role required';
  end if;
  update public.notification_push_queue
  set delivered_at = case when delivery_error is null then now() else null end,
      delivered_tokens = array(
        select distinct unnest(
          delivered_tokens || coalesce(successful_device_tokens, '{}')
        )
      ),
      last_error = left(delivery_error, 300),
      claimed_until = null,
      next_attempt_at = case
        when delivery_error is null then next_attempt_at
        else now() + make_interval(mins => least(60, power(2, attempts)::integer))
      end
  where notification_id = target_notification_id
    and delivered_at is null;
end;
$$;

revoke all on function public.enqueue_due_booking_reminders() from public;
revoke all on function public.claim_notification_pushes(integer) from public;
revoke all on function public.complete_notification_push(uuid, text, text[]) from public;
grant execute on function public.enqueue_due_booking_reminders() to service_role;
grant execute on function public.claim_notification_pushes(integer) to service_role;
grant execute on function public.complete_notification_push(uuid, text, text[]) to service_role;

commit;
-- END MIGRATION 202611150020_push_notifications_and_booking_reminders.sql

-- BEGIN MIGRATION 202611160021_chat_read_state_on_resolve.sql sha256=167c9b63a30caf094cc052372e2269f3f61fbaa9bda0b9b43780cd8829ca7811
begin;

-- A contact's badge counts notifications from every topic with that person.
-- Reading the contact must therefore clear every topic for that pair, while
-- never changing another recipient's notifications.
create or replace function public.mark_contact_chat_notifications_read(
  target_user_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller_id uuid := (select auth.uid());
  caller_role public.campus_role := public.current_campus_role();
begin
  if caller_id is null or caller_role not in ('student', 'staff') then
    raise exception 'Active student or staff account required';
  end if;

  update public.in_app_notifications as notice
  set is_read = true
  where notice.recipient_id = caller_id
    and notice.kind = 'direct_message'
    and not notice.is_read
    and exists (
      select 1
      from public.direct_conversations as conversation
      where conversation.id = notice.conversation_id
        and (
          (caller_role = 'student'
            and conversation.student_id = caller_id
            and conversation.staff_id = target_user_id)
          or
          (caller_role = 'staff'
            and conversation.staff_id = caller_id
            and conversation.student_id = target_user_id)
        )
    );
end;
$$;

revoke all on function public.mark_contact_chat_notifications_read(uuid)
  from public;
grant execute on function public.mark_contact_chat_notifications_read(uuid)
  to authenticated;

-- Resolve still expires pending AI work, and now clears unread notices for
-- the finished topic. Both participants see a resolved topic as finished.
create or replace function public.resolve_direct_conversation(
  target_conversation_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.ai_reply_drafts set status = 'expired', updated_at = now()
  where conversation_id = target_conversation_id and status = 'pending_review'
    and exists (
      select 1 from public.direct_conversations
      where id = target_conversation_id
        and (student_id = (select auth.uid()) or staff_id = (select auth.uid()))
    );
  update public.ai_jobs set status = 'expired', completed_at = now()
  where conversation_id = target_conversation_id and status = 'pending_review'
    and exists (
      select 1 from public.direct_conversations
      where id = target_conversation_id
        and (student_id = (select auth.uid()) or staff_id = (select auth.uid()))
    );
  update public.direct_conversations
  set status = 'resolved', resolved_at = now()
  where id = target_conversation_id and status = 'open'
    and (student_id = (select auth.uid()) or staff_id = (select auth.uid()));
  if not found then
    raise exception 'Conversation not found or not authorized';
  end if;

  update public.in_app_notifications
  set is_read = true
  where conversation_id = target_conversation_id
    and kind = 'direct_message'
    and not is_read;
end;
$$;

-- Repair badges left behind by topics resolved before this migration.
update public.in_app_notifications as notice
set is_read = true
from public.direct_conversations as conversation
where notice.conversation_id = conversation.id
  and notice.kind = 'direct_message'
  and not notice.is_read
  and conversation.status = 'resolved';

commit;
-- END MIGRATION 202611160021_chat_read_state_on_resolve.sql

-- BEGIN MIGRATION 202611160022_visible_chat_avatars.sql sha256=dd302949e1a7fbd6bd6c2a27bce77f3c601b5d2bb1840163f7a09af078015e0e
begin;

-- Profiles are private to their owner and Admin. Expose only the avatar paths
-- of people whose messages this caller may already read, without exposing
-- their email or other profile fields.
create or replace function public.list_visible_chat_avatars(
  target_sender_ids uuid[]
)
returns table (sender_id uuid, avatar_path text)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  caller_id uuid := (select auth.uid());
  caller_role public.campus_role := public.current_campus_role();
begin
  if caller_id is null or caller_role is null then
    raise exception 'Active account required';
  end if;

  if coalesce(array_length(target_sender_ids, 1), 0) > 1000 then
    raise exception 'Too many sender IDs';
  end if;

  return query
  select profile.id, profile.avatar_path
  from public.profiles as profile
  where profile.id = any(target_sender_ids)
    and (
      profile.id = caller_id
      or (
        caller_role in ('student', 'admin')
        and exists (
          select 1 from public.community_messages as message
          where message.sender_id = profile.id
        )
      )
      or (
        caller_role in ('student', 'staff')
        and exists (
          select 1
          from public.direct_messages as message
          join public.direct_conversations as conversation
            on conversation.id = message.conversation_id
          where message.sender_id = profile.id
            and (conversation.student_id = caller_id
              or conversation.staff_id = caller_id)
        )
      )
    );
end;
$$;

revoke all on function public.list_visible_chat_avatars(uuid[]) from public;
grant execute on function public.list_visible_chat_avatars(uuid[])
  to authenticated;

commit;
-- END MIGRATION 202611160022_visible_chat_avatars.sql

-- BEGIN MIGRATION 202611160023_visible_chat_sender_profiles.sql sha256=118a04e41e2eb24ea5d48dc0c8b24d26743c34a6cc7b8babbcfe8b0dd00fbe79
begin;

-- Message rows keep the sender name from send time. Read the current name and
-- avatar only for people whose messages this caller is allowed to see.
create or replace function public.list_visible_chat_sender_profiles(
  target_sender_ids uuid[]
)
returns table (sender_id uuid, full_name text, avatar_path text)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  caller_id uuid := (select auth.uid());
  caller_role public.campus_role := public.current_campus_role();
begin
  if caller_id is null or caller_role is null then
    raise exception 'Active account required';
  end if;

  if coalesce(array_length(target_sender_ids, 1), 0) > 1000 then
    raise exception 'Too many sender IDs';
  end if;

  return query
  select profile.id, profile.full_name, profile.avatar_path
  from public.profiles as profile
  where profile.id = any(target_sender_ids)
    and (
      profile.id = caller_id
      or (
        caller_role in ('student', 'admin')
        and exists (
          select 1 from public.community_messages as message
          where message.sender_id = profile.id
        )
      )
      or (
        caller_role in ('student', 'staff')
        and exists (
          select 1
          from public.direct_messages as message
          join public.direct_conversations as conversation
            on conversation.id = message.conversation_id
          where message.sender_id = profile.id
            and (conversation.student_id = caller_id
              or conversation.staff_id = caller_id)
        )
      )
    );
end;
$$;

revoke all on function public.list_visible_chat_sender_profiles(uuid[])
  from public;
grant execute on function public.list_visible_chat_sender_profiles(uuid[])
  to authenticated;

commit;
-- END MIGRATION 202611160023_visible_chat_sender_profiles.sql

-- BEGIN MIGRATION 202611170024_chat_reactions.sql sha256=274a88d51dc06d1360c5198ac3313f2ab16d40e7d4ec43141bcdf8206cf6f1be
begin;

create table public.chat_reactions (
  id uuid primary key default gen_random_uuid(),
  community_message_id uuid references public.community_messages(id) on delete cascade,
  direct_message_id uuid references public.direct_messages(id) on delete cascade,
  conversation_id uuid references public.direct_conversations(id) on delete cascade,
  scope text generated always as (
    case when direct_message_id is null then 'community' else 'direct' end
  ) stored,
  user_id uuid not null references public.profiles(id) on delete cascade,
  emoji text not null check (emoji in ('👍', '❤️', '😂', '😮', '😢', '🙏')),
  created_at timestamptz not null default now(),
  constraint chat_reactions_target_check check (
    (community_message_id is not null and direct_message_id is null and conversation_id is null)
    or (community_message_id is null and direct_message_id is not null and conversation_id is not null)
  )
);

create unique index chat_reactions_community_user_idx
  on public.chat_reactions (community_message_id, user_id)
  where community_message_id is not null;
create unique index chat_reactions_direct_user_idx
  on public.chat_reactions (direct_message_id, user_id)
  where direct_message_id is not null;
create index chat_reactions_conversation_idx
  on public.chat_reactions (conversation_id);

alter table public.chat_reactions enable row level security;
revoke all on public.chat_reactions from public, anon, authenticated;
grant select on public.chat_reactions to authenticated;

create policy chat_reactions_visible_select on public.chat_reactions
  for select to authenticated using (
    (community_message_id is not null
      and public.current_campus_role() in ('student', 'admin')
      and exists (select 1 from public.community_messages m where m.id = community_message_id))
    or (direct_message_id is not null
      and exists (
        select 1 from public.direct_messages m
        join public.direct_conversations c on c.id = m.conversation_id
        where m.id = direct_message_id and c.id = chat_reactions.conversation_id
          and (c.student_id = (select auth.uid()) or c.staff_id = (select auth.uid()))
      ))
  );

create or replace function public.toggle_chat_reaction(
  target_message_id uuid, target_direct boolean, reaction_emoji text
) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  caller_id uuid := (select auth.uid());
  target_conversation_id uuid;
  existing_reaction public.chat_reactions;
begin
  if caller_id is null or reaction_emoji not in ('👍', '❤️', '😂', '😮', '😢', '🙏')
      or reaction_emoji is null then
    raise exception 'Invalid reaction';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtext(caller_id::text),
    pg_catalog.hashtext(target_message_id::text)
  );
  if target_direct then
    select m.conversation_id into target_conversation_id
    from public.direct_messages m
    join public.direct_conversations c on c.id = m.conversation_id
    where m.id = target_message_id and c.status = 'open'
      and (c.student_id = caller_id or c.staff_id = caller_id)
      and public.current_campus_role() in ('student', 'staff');
    if target_conversation_id is null then
      raise exception 'Message not found or conversation closed';
    end if;
    select * into existing_reaction from public.chat_reactions
    where direct_message_id = target_message_id and user_id = caller_id for update;
  else
    if public.current_campus_role() not in ('student', 'admin')
        or not exists (select 1 from public.community_messages where id = target_message_id) then
      raise exception 'Message not found or not authorized';
    end if;
    select * into existing_reaction from public.chat_reactions
    where community_message_id = target_message_id and user_id = caller_id for update;
  end if;

  if existing_reaction.id is not null then
    if existing_reaction.emoji = reaction_emoji then
      delete from public.chat_reactions where id = existing_reaction.id;
    else
      update public.chat_reactions set emoji = reaction_emoji where id = existing_reaction.id;
    end if;
  elsif target_direct then
    insert into public.chat_reactions (direct_message_id, conversation_id, user_id, emoji)
    values (target_message_id, target_conversation_id, caller_id, reaction_emoji);
  else
    insert into public.chat_reactions (community_message_id, user_id, emoji)
    values (target_message_id, caller_id, reaction_emoji);
  end if;
end;
$$;

revoke all on function public.toggle_chat_reaction(uuid, boolean, text) from public;
grant execute on function public.toggle_chat_reaction(uuid, boolean, text) to authenticated;

alter table public.chat_reactions replica identity full;
do $$ begin
  if not exists (select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'chat_reactions') then
    alter publication supabase_realtime add table public.chat_reactions;
  end if;
end $$;

commit;
-- END MIGRATION 202611170024_chat_reactions.sql

-- BEGIN MIGRATION 202612050025_teacher_attendance_audit.sql sha256=e074692987a46598660d6c59414466b252323bd34021a10dc019f430027e7b88
-- Run the complete file after migrations 001–024. No historical records are deleted.
begin;

create table public.attendance_occurrences (
  id uuid primary key default gen_random_uuid(),
  schedule_id uuid not null references public.class_schedules(id) on delete cascade,
  teacher_id uuid not null references public.profiles(id) on delete cascade,
  class_date date not null,
  title text not null,
  location text not null,
  starts_at timestamptz not null,
  ends_at timestamptz not null check (ends_at > starts_at),
  roster_complete boolean not null default true,
  cancelled_at timestamptz,
  created_at timestamptz not null default now(),
  unique(schedule_id, class_date)
);
create table public.attendance_occurrence_students (
  occurrence_id uuid not null references public.attendance_occurrences(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  primary key(occurrence_id, student_id)
);
alter table public.attendance_sessions add column occurrence_id uuid
  references public.attendance_occurrences(id) on delete set null;
alter table public.attendance_records add column occurrence_id uuid
  references public.attendance_occurrences(id) on delete set null;
-- Old sessions establish that attendance was opened, but cannot establish who
-- was enrolled then. Never manufacture historical absences from today's roster.
insert into public.attendance_occurrences
  (schedule_id, teacher_id, class_date, title, location, starts_at, ends_at, roster_complete)
select distinct on (s.schedule_id, (s.starts_at at time zone 'Asia/Kuala_Lumpur')::date)
  s.schedule_id, c.created_by, (s.starts_at at time zone 'Asia/Kuala_Lumpur')::date,
  c.title, s.location,
  ((s.starts_at at time zone 'Asia/Kuala_Lumpur')::date + c.starts_at) at time zone 'Asia/Kuala_Lumpur',
  greatest(s.expires_at, ((s.starts_at at time zone 'Asia/Kuala_Lumpur')::date + c.starts_at)
    at time zone 'Asia/Kuala_Lumpur' + interval '1 second'), false
from public.attendance_sessions s join public.class_schedules c on c.id = s.schedule_id
order by s.schedule_id, (s.starts_at at time zone 'Asia/Kuala_Lumpur')::date, s.created_at;
update public.attendance_sessions s set occurrence_id = o.id
from public.attendance_occurrences o where o.schedule_id = s.schedule_id
  and o.class_date = (s.starts_at at time zone 'Asia/Kuala_Lumpur')::date;
insert into public.attendance_occurrence_students(occurrence_id, student_id)
select distinct s.occurrence_id, r.student_id from public.attendance_records r
join public.attendance_sessions s on s.id = r.session_id where s.occurrence_id is not null;
-- Old duplicate rows stay intact. New writes get a database-enforced daily key.
create unique index attendance_records_occurrence_student_key
  on public.attendance_records(occurrence_id, student_id) where occurrence_id is not null;
create index attendance_sessions_occurrence_idx on public.attendance_sessions(occurrence_id);
create index attendance_occurrences_teacher_date_idx on public.attendance_occurrences(teacher_id, class_date);

alter table public.attendance_occurrences enable row level security;
alter table public.attendance_occurrence_students enable row level security;
revoke all on public.attendance_occurrences, public.attendance_occurrence_students from anon, authenticated;
-- Only the narrowly scoped, authenticated RPCs below expose roster snapshots.
drop policy if exists attendance_records_own_or_staff_select on public.attendance_records;
create policy attendance_records_own_or_teacher_select on public.attendance_records
for select to authenticated using (
  (public.current_campus_role() = 'student' and student_id = (select auth.uid()))
  or public.current_campus_role() = 'admin'
  or (public.current_campus_role() = 'staff' and exists (
    select 1 from public.attendance_sessions s where s.id = attendance_records.session_id
      and (s.created_by = (select auth.uid()) or exists (select 1 from public.class_schedules c
        where c.id=s.schedule_id and c.created_by=(select auth.uid())))
  ))
);
drop policy if exists attendance_sessions_staff_select on public.attendance_sessions;
create policy attendance_sessions_teacher_select on public.attendance_sessions
for select to authenticated using (
  (public.current_campus_role() = 'staff' and (created_by = (select auth.uid())
    or exists (select 1 from public.class_schedules c where c.id=attendance_sessions.schedule_id
      and c.created_by=(select auth.uid()))))
  or public.current_campus_role() = 'admin'
);

create or replace function public.create_attendance_session(
  session_room_id text, session_schedule_id uuid default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  c public.class_schedules;
  o public.attendance_occurrences;
  r public.campus_rooms;
  s public.attendance_sessions;
  campus_now timestamp;
  instant timestamptz;
  new_code text;
  random_bytes bytea;
  attempt integer;
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'), false) then
    raise exception 'Staff access required';
  end if;
  -- Lock the class before reading its roster; class edits also lock this row.
  select * into c from public.class_schedules where id = session_schedule_id and is_active for update;
  if c.id is null then raise exception 'Schedule not found'; end if;
  if c.created_by <> auth.uid() and public.current_campus_role() <> 'admin' then
    raise exception 'You can only take attendance for your own class';
  end if;
  if c.room_id <> session_room_id then raise exception 'The selected schedule belongs to another room'; end if;
  select * into r from public.campus_rooms where id = c.room_id and is_active;
  if r.id is null then raise exception 'Room not found'; end if;
  instant := clock_timestamp();
  campus_now := instant at time zone 'Asia/Kuala_Lumpur';
  select * into o from public.attendance_occurrences
    where schedule_id = c.id and class_date = campus_now::date;
  if o.id is null then
    if extract(isodow from campus_now) <> c.weekday
      or campus_now < campus_now::date + c.starts_at - interval '3 hours'
      or campus_now >= campus_now::date + c.ends_at then
      raise exception 'Attendance code can only be generated from three hours before class until class ends';
    end if;
    insert into public.attendance_occurrences(schedule_id,teacher_id,class_date,title,location,starts_at,ends_at)
    values(c.id,c.created_by,campus_now::date,c.title,r.block || ' · ' || r.code || ' · ' || r.name,
      (campus_now::date + c.starts_at) at time zone 'Asia/Kuala_Lumpur',
      (campus_now::date + c.ends_at) at time zone 'Asia/Kuala_Lumpur') returning * into o;
    insert into public.attendance_occurrence_students(occurrence_id,student_id)
    select o.id,e.student_id from public.class_enrollments e
    join public.profiles p on p.id=e.student_id and p.role='student' and p.is_active
    where e.schedule_id=c.id;
  end if;
  if instant < o.starts_at - interval '3 hours' or instant >= o.ends_at then
    raise exception 'Attendance code can only be generated from three hours before class until class ends';
  end if;
  -- Rotation affects this class/date only. Other classes stay open.
  update public.attendance_sessions set ended_at=instant where occurrence_id=o.id and ended_at is null;
  for attempt in 1..32 loop
    random_bytes := pg_catalog.uuid_send(pg_catalog.gen_random_uuid());
    new_code := lpad(((get_byte(random_bytes,0)*65536 + get_byte(random_bytes,1)*256
      + get_byte(random_bytes,2)) % 1000000)::text,6,'0');
    begin
      insert into public.attendance_sessions(code,created_by,room_id,schedule_id,occurrence_id,
        location,schedule_label,starts_at,expires_at)
      values(new_code,auth.uid(),c.room_id,c.id,o.id,o.location,o.title,instant,o.ends_at) returning * into s;
      return to_jsonb(s) || jsonb_build_object('server_now',clock_timestamp());
    exception when unique_violation then
      -- A concurrent class may allocate the same six-digit code. Retry boundedly.
    end;
  end loop;
  raise exception 'Could not allocate attendance code. Try again.';
end $$;

create or replace function public.check_in_attendance(
  session_code text, student_device_name text, student_local_ip inet default null
) returns table(session_id uuid, location text, schedule_label text, checked_in_at timestamptz)
language plpgsql security definer set search_path = '' as $$
declare
  s public.attendance_sessions;
  o public.attendance_occurrences;
  instant timestamptz;
begin
  if auth.uid() is null or public.current_campus_role() is distinct from 'student'::public.campus_role then
    raise exception 'Student access required';
  end if;
  if session_code is null or trim(session_code) !~ '^[0-9]{6}$' then
    raise exception 'Attendance session not found';
  end if;
  -- End/rotate and check-in serialize on the same row. Check time AFTER waiting.
  select * into s from public.attendance_sessions a where a.code=trim(session_code) for update;
  if s.id is null or s.ended_at is not null then raise exception 'Attendance session not found'; end if;
  instant := clock_timestamp();
  if instant >= s.expires_at then raise exception 'Attendance session has expired'; end if;
  select * into o from public.attendance_occurrences where id=s.occurrence_id;
  if o.id is null or o.cancelled_at is not null then raise exception 'Attendance session not found'; end if;
  if o.roster_complete then
    if not exists(select 1 from public.attendance_occurrence_students
      where occurrence_id=o.id and student_id=auth.uid()) then
      raise exception 'You are not enrolled in this class';
    end if;
  elsif not exists(select 1 from public.class_enrollments where schedule_id=o.schedule_id and student_id=auth.uid()) then
    -- An already open legacy session can finish, but never acquires a false denominator.
    raise exception 'You are not enrolled in this class';
  end if;
  if instant < o.starts_at or instant >= o.ends_at then
    raise exception 'Students can only check in during the scheduled class time';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(o.id::text || ':' || auth.uid()::text,0));
  if exists(select 1 from public.attendance_records a join public.attendance_sessions x on x.id=a.session_id
    where x.occurrence_id=o.id and a.student_id=auth.uid()) then
    raise exception 'Attendance already recorded';
  end if;
  insert into public.attendance_occurrence_students values(o.id,auth.uid()) on conflict do nothing;
  insert into public.attendance_records(session_id,student_id,occurrence_id,device_name,local_ip,checked_in_at)
  values(s.id,auth.uid(),o.id,left(coalesce(nullif(trim(student_device_name),''),'Unknown device'),120),student_local_ip,instant);
  return query select s.id,s.location,s.schedule_label,instant;
end $$;

create or replace function public.end_attendance_session(target_session_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare s public.attendance_sessions;
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  select * into s from public.attendance_sessions where id=target_session_id for update;
  if s.id is null or (s.created_by<>auth.uid() and public.current_campus_role()<>'admin') then
    raise exception 'Attendance session not found or not authorized';
  end if;
  update public.attendance_sessions set ended_at=coalesce(ended_at,clock_timestamp()) where id=s.id;
end $$;

-- Preserve attendance history when a class is removed from the timetable.
create or replace function public.delete_class_schedule(target_schedule_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare c public.class_schedules;
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  select * into c from public.class_schedules where id=target_schedule_id for update;
  if c.id is null or (c.created_by<>auth.uid() and public.current_campus_role()<>'admin') then
    raise exception 'Class not found or not authorized';
  end if;
  update public.class_schedules set is_active=false where id=c.id;
  update public.attendance_occurrences set cancelled_at=coalesce(cancelled_at,clock_timestamp())
    where schedule_id=c.id and ends_at>clock_timestamp();
  update public.attendance_sessions set ended_at=coalesce(ended_at,clock_timestamp()) where schedule_id=c.id;
end $$;

create function public.list_teacher_attendance_courses()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'title',c.title,
    'room_id',r.id,'room_code',r.code,'room_name',r.name,'block',r.block,'weekday',c.weekday,
    'starts_at',c.starts_at,'ends_at',c.ends_at,'teacher_full_name',p.full_name,
    'created_by',c.created_by,'can_manage',true,'is_active',c.is_active) order by c.is_active desc,c.title)
    from public.class_schedules c join public.campus_rooms r on r.id=c.room_id
    join public.profiles p on p.id=c.created_by where c.created_by=auth.uid() or public.current_campus_role()='admin'),'[]'::jsonb);
end $$;

create function public.get_teacher_attendance_report(target_schedule_id uuid, target_date date)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  c public.class_schedules;
  o public.attendance_occurrences;
  student_rows jsonb;
  instant timestamptz := statement_timestamp();
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  select * into c from public.class_schedules where id=target_schedule_id;
  if c.id is null or (c.created_by<>auth.uid() and public.current_campus_role()<>'admin') then
    raise exception 'Class not found or not authorized';
  end if;
  if target_date is null then raise exception 'Choose a class date'; end if;
  select * into o from public.attendance_occurrences where schedule_id=c.id and class_date=target_date;
  select coalesce(jsonb_agg(jsonb_build_object('student_id',p.id,'full_name',p.full_name,
    'email',p.email,'student_number',p.student_id,
    'status',case when a.checked_in_at is not null then 'attended'
      when o.id is null then 'not_opened'
      when o.cancelled_at is not null then 'cancelled'
      when not o.roster_complete then 'unknown'
      when instant < o.ends_at then 'pending' else 'absent' end,
    'checked_in_at',a.checked_in_at,'reported_ip',host(a.local_ip),'device_name',a.device_name)
    order by p.full_name,p.id),'[]'::jsonb) into student_rows
  from public.profiles p
  left join lateral (
    select ar.checked_in_at,ar.local_ip,ar.device_name from public.attendance_records ar
    join public.attendance_sessions s on s.id=ar.session_id
    where s.occurrence_id=o.id and ar.student_id=p.id
    order by ar.checked_in_at,ar.id limit 1
  ) a on true
  where (o.id is not null and exists(select 1 from public.attendance_occurrence_students os
    where os.occurrence_id=o.id and os.student_id=p.id))
    or (o.id is null and c.is_active and extract(isodow from target_date)=c.weekday
      and p.is_active and p.role='student' and exists(select 1 from public.class_enrollments e
        where e.schedule_id=c.id and e.student_id=p.id));
  return jsonb_build_object('schedule_id',c.id,'title',coalesce(o.title,c.title),'class_date',target_date,
    'server_now',instant,'has_occurrence',o.id is not null,'roster_complete',coalesce(o.roster_complete,false),
    'cancelled',o.cancelled_at is not null,'closed',coalesce(instant>=o.ends_at,false),'scheduled_day',o.id is not null or extract(isodow from target_date)=c.weekday,
    'starts_at',o.starts_at,'ends_at',o.ends_at,'location',o.location,'students',student_rows);
end $$;

create function public.get_student_attendance_today_v2()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare d date := (statement_timestamp() at time zone 'Asia/Kuala_Lumpur')::date;
begin
  if auth.uid() is null or public.current_campus_role() is distinct from 'student'::public.campus_role then
    raise exception 'Student access required';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object('schedule_id',c.id,'title',coalesce(o.title,c.title),
    'room_code',r.code,'room_name',r.name,'block',r.block,
    'starts_at',coalesce((o.starts_at at time zone 'Asia/Kuala_Lumpur')::time,c.starts_at),
    'ends_at',coalesce((o.ends_at at time zone 'Asia/Kuala_Lumpur')::time,c.ends_at),
    'attended',a.attended,'status',case when a.attended then 'attended' when o.id is null then 'not_opened'
      when o.cancelled_at is not null then 'cancelled'
      when not o.roster_complete then 'unknown' when statement_timestamp()<o.ends_at then 'pending' else 'absent' end)
    order by coalesce(o.starts_at,(d+c.starts_at) at time zone 'Asia/Kuala_Lumpur'))
    from public.class_schedules c join public.campus_rooms r on r.id=c.room_id
    left join public.attendance_occurrences o on o.schedule_id=c.id and o.class_date=d
    cross join lateral(select exists(select 1 from public.attendance_records ar
      join public.attendance_sessions s on s.id=ar.session_id where s.occurrence_id=o.id and ar.student_id=auth.uid()) attended) a
    where (o.id is not null and exists(select 1 from public.attendance_occurrence_students os
      where os.occurrence_id=o.id and os.student_id=auth.uid()))
      or (o.id is null and c.is_active and c.weekday=extract(isodow from d)
        and exists(select 1 from public.class_enrollments e where e.schedule_id=c.id and e.student_id=auth.uid()))),'[]'::jsonb);
end $$;

revoke all on function public.list_teacher_attendance_courses() from public, anon;
revoke all on function public.get_teacher_attendance_report(uuid,date) from public, anon;
revoke all on function public.get_student_attendance_today_v2() from public, anon;
grant execute on function public.list_teacher_attendance_courses() to authenticated;
grant execute on function public.get_teacher_attendance_report(uuid,date) to authenticated;
grant execute on function public.get_student_attendance_today_v2() to authenticated;
-- Replacements retain the previous explicit execute grants.

-- Harden the adjacent enrollment chain; previous grants are retained.
create or replace function public.list_active_students()
returns table (id uuid, email text, full_name text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff', 'admin'),false) then
    raise exception 'Staff access required';
  end if;
  return query
  select profile.id, profile.email, profile.full_name
  from public.profiles as profile
  where profile.role = 'student' and profile.is_active
  order by profile.full_name, profile.email;
end;
$$;

create or replace function public.create_class_schedule_with_students(
  class_title text,
  target_room_id text,
  class_weekday smallint,
  class_start time,
  class_end time,
  student_ids uuid[]
)
returns public.class_schedules
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_schedule public.class_schedules;
  requested_count integer;
  valid_count integer;
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff', 'admin'),false) then
    raise exception 'Staff access required';
  end if;
  if char_length(trim(class_title)) < 2 then
    raise exception 'Course title is required';
  end if;
  if class_weekday not between 1 and 7 or class_end <= class_start then
    raise exception 'Choose a valid class day and time';
  end if;
  if not exists (
    select 1 from public.campus_rooms
    where id = target_room_id and is_active
  ) then
    raise exception 'Room not found';
  end if;
  if exists (
    select 1 from public.class_schedules
    where room_id = target_room_id
      and weekday = class_weekday
      and is_active
      and starts_at < class_end
      and ends_at > class_start
  ) then
    raise exception 'This room already has a class during that time';
  end if;

  requested_count := coalesce(array_length(student_ids, 1), 0);
  select count(*) into valid_count
  from public.profiles
  where id = any(coalesce(student_ids, array[]::uuid[]))
    and role = 'student' and is_active;
  if requested_count = 0 or valid_count <> requested_count then
    raise exception 'Choose at least one valid student';
  end if;

  insert into public.class_schedules (
    title, room_id, weekday, starts_at, ends_at, created_by
  ) values (
    trim(class_title), target_room_id, class_weekday, class_start, class_end,
    (select auth.uid())
  ) returning * into created_schedule;

  insert into public.class_enrollments (schedule_id, student_id, enrolled_by)
  select created_schedule.id, student_id, (select auth.uid())
  from unnest(student_ids) as student_id;

  return created_schedule;
end;
$$;

create or replace function public.get_schedule_student_ids(
  target_schedule_id uuid
)
returns setof uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  if not exists (
    select 1 from public.class_schedules as schedule
    where schedule.id = target_schedule_id
      and (
        schedule.created_by = (select auth.uid()) or
        public.current_campus_role() = 'admin'
      )
  ) then
    raise exception 'Class not found or not authorized';
  end if;
  return query
  select enrollment.student_id
  from public.class_enrollments as enrollment
  where enrollment.schedule_id = target_schedule_id
  order by enrollment.created_at;
end;
$$;

create or replace function public.update_class_schedule_with_students(
  target_schedule_id uuid,
  class_title text,
  target_room_id text,
  class_weekday smallint,
  class_start time,
  class_end time,
  student_ids uuid[]
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  requested_count integer;
  valid_count integer;
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  if not exists (
    select 1 from public.class_schedules as schedule
    where schedule.id = target_schedule_id
      and (
        schedule.created_by = (select auth.uid()) or
        public.current_campus_role() = 'admin'
      )
  ) then raise exception 'Class not found or not authorized'; end if;
  if char_length(trim(class_title)) < 2 then
    raise exception 'Course title is required';
  end if;
  if class_weekday not between 1 and 7 or class_end <= class_start then
    raise exception 'Choose a valid day and time range';
  end if;
  if not exists (
    select 1 from public.campus_rooms as room
    where room.id = target_room_id and room.is_active
  ) then raise exception 'Room not found'; end if;
  if exists (
    select 1 from public.class_schedules as schedule
    where schedule.id <> target_schedule_id
      and schedule.room_id = target_room_id
      and schedule.weekday = class_weekday
      and schedule.is_active
      and schedule.starts_at < class_end
      and schedule.ends_at > class_start
  ) then raise exception 'This room already has a class during that time'; end if;

  requested_count := coalesce(array_length(student_ids, 1), 0);
  select count(*) into valid_count
  from public.profiles as profile
  where profile.id = any(coalesce(student_ids, array[]::uuid[]))
    and profile.role = 'student' and profile.is_active;
  if requested_count = 0 or valid_count <> requested_count then
    raise exception 'Choose at least one valid student';
  end if;

  update public.class_schedules as schedule set
    title = trim(class_title), room_id = target_room_id,
    weekday = class_weekday, starts_at = class_start, ends_at = class_end
  where schedule.id = target_schedule_id;
  delete from public.class_enrollments as enrollment
  where enrollment.schedule_id = target_schedule_id
    and not (enrollment.student_id = any(student_ids));
  insert into public.class_enrollments (schedule_id, student_id, enrolled_by)
  select target_schedule_id, selected_id, (select auth.uid())
  from unnest(student_ids) as selected_id
  on conflict (schedule_id,student_id) do nothing;
end;
$$;

create or replace function public.get_attendance_today()
returns table(schedule_id uuid,title text,room_code text,room_name text,block text,starts_at time,ends_at time,attended boolean)
language sql stable security definer set search_path = '' as $$
  select x.schedule_id,x.title,x.room_code,x.room_name,x.block,x.starts_at,x.ends_at,x.attended
  from jsonb_to_recordset(public.get_student_attendance_today_v2()) as x(
    schedule_id uuid,title text,room_code text,room_name text,block text,starts_at time,ends_at time,attended boolean);
$$;

create or replace function public.create_class_schedule(
  class_title text,
  target_room_id text,
  class_weekday smallint,
  class_start time,
  class_end time
)
returns public.class_schedules
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_schedule public.class_schedules;
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  if trim(class_title) = '' then
    raise exception 'Course title is required';
  end if;
  if class_weekday not between 1 and 7 then
    raise exception 'Choose a valid weekday';
  end if;
  if class_end <= class_start then
    raise exception 'Class end time must be after its start time';
  end if;
  if not exists (
    select 1 from public.campus_rooms
    where id = target_room_id and is_active
  ) then
    raise exception 'Room not found';
  end if;
  if exists (
    select 1 from public.class_schedules
    where room_id = target_room_id
      and weekday = class_weekday
      and is_active
      and starts_at < class_end
      and ends_at > class_start
  ) then
    raise exception 'This room already has a class during that time';
  end if;

  insert into public.class_schedules (
    title, room_id, weekday, starts_at, ends_at, created_by
  ) values (
    trim(class_title), target_room_id, class_weekday, class_start, class_end,
    (select auth.uid())
  ) returning * into created_schedule;
  return created_schedule;
end;
$$;

create or replace function public.is_schedule_member(target_schedule_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(public.current_campus_role()='student',false) and exists (
    select 1 from public.class_enrollments where schedule_id=target_schedule_id and student_id=auth.uid()
  );
$$;

notify pgrst, 'reload schema';
commit;
-- END MIGRATION 202612050025_teacher_attendance_audit.sql

-- BEGIN MIGRATION 202612050026_attendance_snapshot_location.sql sha256=79a9dd5bcb959ce82e9a57c36c0fa6e000de13f91cdacb5223ee3df8331191a6
-- Keep student attendance location consistent with the frozen teacher report.
begin;
create or replace function public.get_student_attendance_today_v2()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare d date := (statement_timestamp() at time zone 'Asia/Kuala_Lumpur')::date;
begin
  if auth.uid() is null or public.current_campus_role() is distinct from 'student'::public.campus_role then
    raise exception 'Student access required';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object('schedule_id',c.id,'title',coalesce(o.title,c.title),
    'location',o.location,'room_code',r.code,'room_name',r.name,'block',r.block,
    'starts_at',coalesce((o.starts_at at time zone 'Asia/Kuala_Lumpur')::time,c.starts_at),
    'ends_at',coalesce((o.ends_at at time zone 'Asia/Kuala_Lumpur')::time,c.ends_at),
    'attended',a.attended,'status',case when a.attended then 'attended' when o.id is null then 'not_opened'
      when o.cancelled_at is not null then 'cancelled'
      when not o.roster_complete then 'unknown' when statement_timestamp()<o.ends_at then 'pending' else 'absent' end)
    order by coalesce(o.starts_at,(d+c.starts_at) at time zone 'Asia/Kuala_Lumpur'))
    from public.class_schedules c join public.campus_rooms r on r.id=c.room_id
    left join public.attendance_occurrences o on o.schedule_id=c.id and o.class_date=d
    cross join lateral(select exists(select 1 from public.attendance_records ar
      join public.attendance_sessions s on s.id=ar.session_id where s.occurrence_id=o.id and ar.student_id=auth.uid()) attended) a
    where (o.id is not null and exists(select 1 from public.attendance_occurrence_students os
      where os.occurrence_id=o.id and os.student_id=auth.uid()))
      or (o.id is null and c.is_active and c.weekday=extract(isodow from d)
        and exists(select 1 from public.class_enrollments e where e.schedule_id=c.id and e.student_id=auth.uid()))),'[]'::jsonb);
end $$;
notify pgrst, 'reload schema';
commit;
-- END MIGRATION 202612050026_attendance_snapshot_location.sql

-- BEGIN MIGRATION 202612050027_shared_staff_schedules.sql sha256=dfaec35275705e15765579b45aefa31efeaf88c0561e156daf008dc25af08fa7
-- Shared timetable visibility is separate from private attendance/roster access.
begin;

create or replace function public.list_visible_class_schedules()
returns table (
  id uuid, title text, room_id text, room_code text, room_name text,
  block text, weekday smallint, starts_at time, ends_at time,
  teacher_full_name text, created_by uuid, can_manage boolean
)
language sql stable security definer set search_path = '' as $$
  select c.id,c.title,c.room_id,r.code,r.name,r.block,c.weekday,c.starts_at,c.ends_at,
    coalesce(nullif(trim(p.full_name),''),left(p.email,5)),c.created_by,
    (c.created_by=auth.uid() or public.current_campus_role()='admin')
  from public.class_schedules c
  join public.campus_rooms r on r.id=c.room_id
  join public.profiles p on p.id=c.created_by
  where c.is_active and auth.uid() is not null and (
    public.current_campus_role() in ('staff','admin')
    or (public.current_campus_role()='student' and public.is_schedule_member(c.id))
  )
  order by c.weekday,c.starts_at,c.title,c.id;
$$;

drop policy if exists class_schedules_authenticated_select on public.class_schedules;
drop policy if exists class_schedules_enrolled_or_staff_select on public.class_schedules;
create policy class_schedules_enrolled_or_staff_select on public.class_schedules
for select to authenticated using (
  is_active and (
    public.current_campus_role() in ('staff','admin')
    or (public.current_campus_role()='student' and public.is_schedule_member(id))
  )
);
alter table public.class_schedules enable row level security;
grant select on public.class_schedules to authenticated;
revoke all on function public.list_visible_class_schedules() from public, anon;
grant execute on function public.list_visible_class_schedules() to authenticated;

-- Only invalidation events are used by Flutter; authoritative data comes from
-- the scoped RPC. Refresh/resume also recover missed delete/disconnect events.
do $$
begin
  if exists(select 1 from pg_publication where pubname='supabase_realtime') then
    if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime'
      and schemaname='public' and tablename='class_schedules') then
      alter publication supabase_realtime add table public.class_schedules;
    end if;
    if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime'
      and schemaname='public' and tablename='class_enrollments') then
      alter publication supabase_realtime add table public.class_enrollments;
    end if;
  end if;
end $$;
notify pgrst, 'reload schema';
commit;
-- END MIGRATION 202612050027_shared_staff_schedules.sql

-- BEGIN MIGRATION 202612050028_private_course_visibility.sql sha256=2676a46ebeb75018a0504b7695ce78e852d4a3dc92039eae199dfc1f6558b356
-- Correct 027: courses belong only to their creator and assigned students.
-- Admin has NO cross-owner course/attendance override. Apply after 027.
begin;

create or replace function public.owns_class_schedule(target_schedule_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null
    and coalesce(public.current_campus_role() in ('staff','admin'),false)
    and exists(select 1 from public.class_schedules c
      where c.id=target_schedule_id and c.created_by=auth.uid());
$$;
revoke all on function public.owns_class_schedule(uuid) from public, anon;
grant execute on function public.owns_class_schedule(uuid) to authenticated;

create or replace function public.list_visible_class_schedules()
returns table (
  id uuid,title text,room_id text,room_code text,room_name text,block text,
  weekday smallint,starts_at time,ends_at time,teacher_full_name text,
  created_by uuid,can_manage boolean
)
language sql stable security definer set search_path = '' as $$
  select c.id,c.title,c.room_id,r.code,r.name,r.block,c.weekday,c.starts_at,c.ends_at,
    coalesce(nullif(trim(p.full_name),''),left(p.email,5)),c.created_by,
    public.owns_class_schedule(c.id)
  from public.class_schedules c join public.campus_rooms r on r.id=c.room_id
  join public.profiles p on p.id=c.created_by
  where c.is_active and (public.owns_class_schedule(c.id)
    or (public.current_campus_role()='student' and public.is_schedule_member(c.id)))
  order by c.weekday,c.starts_at,c.title,c.id;
$$;
revoke all on function public.list_visible_class_schedules() from public, anon;
grant execute on function public.list_visible_class_schedules() to authenticated;

-- Drop every previously introduced permissive policy; SELECT policies combine OR.
drop policy if exists class_schedules_authenticated_select on public.class_schedules;
drop policy if exists class_schedules_enrolled_or_staff_select on public.class_schedules;
drop policy if exists class_schedules_creator_or_enrolled_select on public.class_schedules;
create policy class_schedules_creator_or_enrolled_select on public.class_schedules
for select to authenticated using (
  is_active and (public.owns_class_schedule(id)
    or (public.current_campus_role()='student' and public.is_schedule_member(id)))
);
alter table public.class_schedules enable row level security;

drop policy if exists class_enrollments_own_or_staff_select on public.class_enrollments;
drop policy if exists class_enrollments_creator_or_student_select on public.class_enrollments;
create policy class_enrollments_creator_or_student_select on public.class_enrollments
for select to authenticated using (
  public.owns_class_schedule(schedule_id)
  or (public.current_campus_role()='student' and student_id=auth.uid())
);
alter table public.class_enrollments enable row level security;

-- Attendance data and active QR codes are also course-private, including Admin.
drop policy if exists attendance_sessions_staff_select on public.attendance_sessions;
drop policy if exists attendance_sessions_teacher_select on public.attendance_sessions;
create policy attendance_sessions_teacher_select on public.attendance_sessions
for select to authenticated using (public.owns_class_schedule(schedule_id));
drop policy if exists attendance_records_own_or_staff_select on public.attendance_records;
drop policy if exists attendance_records_own_or_teacher_select on public.attendance_records;
create policy attendance_records_own_or_teacher_select on public.attendance_records
for select to authenticated using (
  (public.current_campus_role()='student' and student_id=auth.uid())
  or exists(select 1 from public.attendance_sessions s
    where s.id=attendance_records.session_id and public.owns_class_schedule(s.schedule_id))
);
create or replace function public.create_attendance_session(
  session_room_id text, session_schedule_id uuid default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  c public.class_schedules;
  o public.attendance_occurrences;
  r public.campus_rooms;
  s public.attendance_sessions;
  campus_now timestamp;
  instant timestamptz;
  new_code text;
  random_bytes bytea;
  attempt integer;
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'), false) then
    raise exception 'Staff access required';
  end if;
  -- Lock the class before reading its roster; class edits also lock this row.
  select * into c from public.class_schedules where id = session_schedule_id and is_active for update;
  if c.id is null then raise exception 'Schedule not found'; end if;
  if c.created_by <> auth.uid() then
    raise exception 'You can only take attendance for your own class';
  end if;
  if c.room_id <> session_room_id then raise exception 'The selected schedule belongs to another room'; end if;
  select * into r from public.campus_rooms where id = c.room_id and is_active;
  if r.id is null then raise exception 'Room not found'; end if;
  instant := clock_timestamp();
  campus_now := instant at time zone 'Asia/Kuala_Lumpur';
  select * into o from public.attendance_occurrences
    where schedule_id = c.id and class_date = campus_now::date;
  if o.id is null then
    if extract(isodow from campus_now) <> c.weekday
      or campus_now < campus_now::date + c.starts_at - interval '3 hours'
      or campus_now >= campus_now::date + c.ends_at then
      raise exception 'Attendance code can only be generated from three hours before class until class ends';
    end if;
    insert into public.attendance_occurrences(schedule_id,teacher_id,class_date,title,location,starts_at,ends_at)
    values(c.id,c.created_by,campus_now::date,c.title,r.block || ' · ' || r.code || ' · ' || r.name,
      (campus_now::date + c.starts_at) at time zone 'Asia/Kuala_Lumpur',
      (campus_now::date + c.ends_at) at time zone 'Asia/Kuala_Lumpur') returning * into o;
    insert into public.attendance_occurrence_students(occurrence_id,student_id)
    select o.id,e.student_id from public.class_enrollments e
    join public.profiles p on p.id=e.student_id and p.role='student' and p.is_active
    where e.schedule_id=c.id;
  end if;
  if instant < o.starts_at - interval '3 hours' or instant >= o.ends_at then
    raise exception 'Attendance code can only be generated from three hours before class until class ends';
  end if;
  -- Rotation affects this class/date only. Other classes stay open.
  update public.attendance_sessions set ended_at=instant where occurrence_id=o.id and ended_at is null;
  for attempt in 1..32 loop
    random_bytes := pg_catalog.uuid_send(pg_catalog.gen_random_uuid());
    new_code := lpad(((get_byte(random_bytes,0)*65536 + get_byte(random_bytes,1)*256
      + get_byte(random_bytes,2)) % 1000000)::text,6,'0');
    begin
      insert into public.attendance_sessions(code,created_by,room_id,schedule_id,occurrence_id,
        location,schedule_label,starts_at,expires_at)
      values(new_code,auth.uid(),c.room_id,c.id,o.id,o.location,o.title,instant,o.ends_at) returning * into s;
      return to_jsonb(s) || jsonb_build_object('server_now',clock_timestamp());
    exception when unique_violation then
      -- A concurrent class may allocate the same six-digit code. Retry boundedly.
    end;
  end loop;
  raise exception 'Could not allocate attendance code. Try again.';
end $$;

create or replace function public.end_attendance_session(target_session_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare s public.attendance_sessions;
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  select * into s from public.attendance_sessions where id=target_session_id for update;
  if s.id is null or not public.owns_class_schedule(s.schedule_id) then
    raise exception 'Attendance session not found or not authorized';
  end if;
  update public.attendance_sessions set ended_at=coalesce(ended_at,clock_timestamp()) where id=s.id;
end $$;

create or replace function public.delete_class_schedule(target_schedule_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare c public.class_schedules;
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  select * into c from public.class_schedules where id=target_schedule_id for update;
  if c.id is null or c.created_by<>auth.uid() then
    raise exception 'Class not found or not authorized';
  end if;
  update public.class_schedules set is_active=false where id=c.id;
  update public.attendance_occurrences set cancelled_at=coalesce(cancelled_at,clock_timestamp())
    where schedule_id=c.id and ends_at>clock_timestamp();
  update public.attendance_sessions set ended_at=coalesce(ended_at,clock_timestamp()) where schedule_id=c.id;
end $$;

create or replace function public.list_teacher_attendance_courses()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'title',c.title,
    'room_id',r.id,'room_code',r.code,'room_name',r.name,'block',r.block,'weekday',c.weekday,
    'starts_at',c.starts_at,'ends_at',c.ends_at,'teacher_full_name',p.full_name,
    'created_by',c.created_by,'can_manage',true,'is_active',c.is_active) order by c.is_active desc,c.title)
    from public.class_schedules c join public.campus_rooms r on r.id=c.room_id
    join public.profiles p on p.id=c.created_by where c.created_by=auth.uid()),'[]'::jsonb);
end $$;

create or replace function public.get_teacher_attendance_report(target_schedule_id uuid, target_date date)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  c public.class_schedules;
  o public.attendance_occurrences;
  student_rows jsonb;
  instant timestamptz := statement_timestamp();
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  select * into c from public.class_schedules where id=target_schedule_id;
  if c.id is null or c.created_by<>auth.uid() then
    raise exception 'Class not found or not authorized';
  end if;
  if target_date is null then raise exception 'Choose a class date'; end if;
  select * into o from public.attendance_occurrences where schedule_id=c.id and class_date=target_date;
  select coalesce(jsonb_agg(jsonb_build_object('student_id',p.id,'full_name',p.full_name,
    'email',p.email,'student_number',p.student_id,
    'status',case when a.checked_in_at is not null then 'attended'
      when o.id is null then 'not_opened'
      when o.cancelled_at is not null then 'cancelled'
      when not o.roster_complete then 'unknown'
      when instant < o.ends_at then 'pending' else 'absent' end,
    'checked_in_at',a.checked_in_at,'reported_ip',host(a.local_ip),'device_name',a.device_name)
    order by p.full_name,p.id),'[]'::jsonb) into student_rows
  from public.profiles p
  left join lateral (
    select ar.checked_in_at,ar.local_ip,ar.device_name from public.attendance_records ar
    join public.attendance_sessions s on s.id=ar.session_id
    where s.occurrence_id=o.id and ar.student_id=p.id
    order by ar.checked_in_at,ar.id limit 1
  ) a on true
  where (o.id is not null and exists(select 1 from public.attendance_occurrence_students os
    where os.occurrence_id=o.id and os.student_id=p.id))
    or (o.id is null and c.is_active and extract(isodow from target_date)=c.weekday
      and p.is_active and p.role='student' and exists(select 1 from public.class_enrollments e
        where e.schedule_id=c.id and e.student_id=p.id));
  return jsonb_build_object('schedule_id',c.id,'title',coalesce(o.title,c.title),'class_date',target_date,
    'server_now',instant,'has_occurrence',o.id is not null,'roster_complete',coalesce(o.roster_complete,false),
    'cancelled',o.cancelled_at is not null,'closed',coalesce(instant>=o.ends_at,false),'scheduled_day',o.id is not null or extract(isodow from target_date)=c.weekday,
    'starts_at',o.starts_at,'ends_at',o.ends_at,'location',o.location,'students',student_rows);
end $$;

create or replace function public.get_schedule_student_ids(
  target_schedule_id uuid
)
returns setof uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  if not exists (
    select 1 from public.class_schedules as schedule
    where schedule.id = target_schedule_id
      and (
        schedule.created_by = (select auth.uid())
      )
  ) then
    raise exception 'Class not found or not authorized';
  end if;
  return query
  select enrollment.student_id
  from public.class_enrollments as enrollment
  where enrollment.schedule_id = target_schedule_id
  order by enrollment.created_at;
end;
$$;

create or replace function public.update_class_schedule_with_students(
  target_schedule_id uuid,
  class_title text,
  target_room_id text,
  class_weekday smallint,
  class_start time,
  class_end time,
  student_ids uuid[]
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  requested_count integer;
  valid_count integer;
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  if not exists (
    select 1 from public.class_schedules as schedule
    where schedule.id = target_schedule_id
      and (
        schedule.created_by = (select auth.uid())
      )
  ) then raise exception 'Class not found or not authorized'; end if;
  if char_length(trim(class_title)) < 2 then
    raise exception 'Course title is required';
  end if;
  if class_weekday not between 1 and 7 or class_end <= class_start then
    raise exception 'Choose a valid day and time range';
  end if;
  if not exists (
    select 1 from public.campus_rooms as room
    where room.id = target_room_id and room.is_active
  ) then raise exception 'Room not found'; end if;
  if exists (
    select 1 from public.class_schedules as schedule
    where schedule.id <> target_schedule_id
      and schedule.room_id = target_room_id
      and schedule.weekday = class_weekday
      and schedule.is_active
      and schedule.starts_at < class_end
      and schedule.ends_at > class_start
  ) then raise exception 'This room already has a class during that time'; end if;

  requested_count := coalesce(array_length(student_ids, 1), 0);
  select count(*) into valid_count
  from public.profiles as profile
  where profile.id = any(coalesce(student_ids, array[]::uuid[]))
    and profile.role = 'student' and profile.is_active;
  if requested_count = 0 or valid_count <> requested_count then
    raise exception 'Choose at least one valid student';
  end if;

  update public.class_schedules as schedule set
    title = trim(class_title), room_id = target_room_id,
    weekday = class_weekday, starts_at = class_start, ends_at = class_end
  where schedule.id = target_schedule_id;
  delete from public.class_enrollments as enrollment
  where enrollment.schedule_id = target_schedule_id
    and not (enrollment.student_id = any(student_ids));
  insert into public.class_enrollments (schedule_id, student_id, enrolled_by)
  select target_schedule_id, selected_id, (select auth.uid())
  from unnest(student_ids) as selected_id
  on conflict (schedule_id,student_id) do nothing;
end;
$$;
notify pgrst, 'reload schema';
commit;
-- END MIGRATION 202612050028_private_course_visibility.sql

-- BEGIN MIGRATION 202612050029_schedule_conflict_guards.sql sha256=98f0400d14056d552be3a07f170ca17b207852a7beae95a366f23c87533fd343
-- Serialize timetable mutations and validate cross-owner conflicts without
-- widening creator/enrolled-only visibility from 028. No existing rows changed.
begin;

-- Schedule writes are infrequent. One transaction-level lock covers BOTH room
-- and student resources, with a consistent order across create/edit/archive.
-- This avoids the write-skew race of two callers both observing an empty slot.
create or replace function public.assert_class_schedule_slot(
  target_room_id text, class_weekday smallint, class_start time, class_end time,
  student_ids uuid[], excluded_schedule_id uuid default null
) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform pg_catalog.pg_advisory_xact_lock(718251,29);
  if exists(select 1 from public.class_schedules c
    where c.is_active and c.id is distinct from excluded_schedule_id
      and c.room_id=target_room_id and c.weekday=class_weekday
      and c.starts_at<class_end and c.ends_at>class_start) then
    raise exception 'This room already has a class during that time';
  end if;
  if exists(select 1 from public.class_enrollments e
    join public.class_schedules c on c.id=e.schedule_id
    where c.is_active and c.id is distinct from excluded_schedule_id
      and c.weekday=class_weekday and c.starts_at<class_end and c.ends_at>class_start
      and e.student_id=any(coalesce(student_ids,array[]::uuid[]))) then
    raise exception 'Students already have a class during that time';
  end if;
end $$;
-- Internal only: callers cannot use this function to probe another user's data.
revoke all on function public.assert_class_schedule_slot(text,smallint,time,time,uuid[],uuid) from public,anon,authenticated;
create or replace function public.create_class_schedule_with_students(
  class_title text,
  target_room_id text,
  class_weekday smallint,
  class_start time,
  class_end time,
  student_ids uuid[]
)
returns public.class_schedules
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_schedule public.class_schedules;
  requested_count integer;
  valid_count integer;
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff', 'admin'),false) then
    raise exception 'Staff access required';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(718251,29);
  if char_length(trim(class_title)) < 2 then
    raise exception 'Course title is required';
  end if;
  if class_weekday not between 1 and 7 or class_end <= class_start then
    raise exception 'Choose a valid class day and time';
  end if;
  if not exists (
    select 1 from public.campus_rooms
    where id = target_room_id and is_active
  ) then
    raise exception 'Room not found';
  end if;
  perform public.assert_class_schedule_slot(target_room_id,class_weekday,class_start,class_end,student_ids,null);

  requested_count := coalesce(array_length(student_ids, 1), 0);
  select count(*) into valid_count
  from public.profiles
  where id = any(coalesce(student_ids, array[]::uuid[]))
    and role = 'student' and is_active;
  if requested_count = 0 or valid_count <> requested_count then
    raise exception 'Choose at least one valid student';
  end if;

  insert into public.class_schedules (
    title, room_id, weekday, starts_at, ends_at, created_by
  ) values (
    trim(class_title), target_room_id, class_weekday, class_start, class_end,
    (select auth.uid())
  ) returning * into created_schedule;

  insert into public.class_enrollments (schedule_id, student_id, enrolled_by)
  select created_schedule.id, student_id, (select auth.uid())
  from unnest(student_ids) as student_id;

  return created_schedule;
end;
$$;

create or replace function public.update_class_schedule_with_students(
  target_schedule_id uuid,
  class_title text,
  target_room_id text,
  class_weekday smallint,
  class_start time,
  class_end time,
  student_ids uuid[]
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  requested_count integer;
  valid_count integer;
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(718251,29);
  if not exists (
    select 1 from public.class_schedules as schedule
    where schedule.id = target_schedule_id
      and (
        schedule.created_by = (select auth.uid())
      )
  ) then raise exception 'Class not found or not authorized'; end if;
  if char_length(trim(class_title)) < 2 then
    raise exception 'Course title is required';
  end if;
  if class_weekday not between 1 and 7 or class_end <= class_start then
    raise exception 'Choose a valid day and time range';
  end if;
  if not exists (
    select 1 from public.campus_rooms as room
    where room.id = target_room_id and room.is_active
  ) then raise exception 'Room not found'; end if;
  perform public.assert_class_schedule_slot(target_room_id,class_weekday,class_start,class_end,student_ids,target_schedule_id);

  requested_count := coalesce(array_length(student_ids, 1), 0);
  select count(*) into valid_count
  from public.profiles as profile
  where profile.id = any(coalesce(student_ids, array[]::uuid[]))
    and profile.role = 'student' and profile.is_active;
  if requested_count = 0 or valid_count <> requested_count then
    raise exception 'Choose at least one valid student';
  end if;

  update public.class_schedules as schedule set
    title = trim(class_title), room_id = target_room_id,
    weekday = class_weekday, starts_at = class_start, ends_at = class_end
  where schedule.id = target_schedule_id;
  delete from public.class_enrollments as enrollment
  where enrollment.schedule_id = target_schedule_id
    and not (enrollment.student_id = any(student_ids));
  insert into public.class_enrollments (schedule_id, student_id, enrolled_by)
  select target_schedule_id, selected_id, (select auth.uid())
  from unnest(student_ids) as selected_id
  on conflict (schedule_id,student_id) do nothing;
end;
$$;

create or replace function public.create_class_schedule(
  class_title text,
  target_room_id text,
  class_weekday smallint,
  class_start time,
  class_end time
)
returns public.class_schedules
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_schedule public.class_schedules;
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(718251,29);
  if trim(class_title) = '' then
    raise exception 'Course title is required';
  end if;
  if class_weekday not between 1 and 7 then
    raise exception 'Choose a valid weekday';
  end if;
  if class_end <= class_start then
    raise exception 'Class end time must be after its start time';
  end if;
  if not exists (
    select 1 from public.campus_rooms
    where id = target_room_id and is_active
  ) then
    raise exception 'Room not found';
  end if;
  perform public.assert_class_schedule_slot(target_room_id,class_weekday,class_start,class_end,array[]::uuid[],null);

  insert into public.class_schedules (
    title, room_id, weekday, starts_at, ends_at, created_by
  ) values (
    trim(class_title), target_room_id, class_weekday, class_start, class_end,
    (select auth.uid())
  ) returning * into created_schedule;
  return created_schedule;
end;
$$;

create or replace function public.delete_class_schedule(target_schedule_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare c public.class_schedules;
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(718251,29);
  select * into c from public.class_schedules where id=target_schedule_id for update;
  if c.id is null or c.created_by<>auth.uid() then
    raise exception 'Class not found or not authorized';
  end if;
  update public.class_schedules set is_active=false where id=c.id;
  update public.attendance_occurrences set cancelled_at=coalesce(cancelled_at,clock_timestamp())
    where schedule_id=c.id and ends_at>clock_timestamp();
  update public.attendance_sessions set ended_at=coalesce(ended_at,clock_timestamp()) where schedule_id=c.id;
end $$;
notify pgrst, 'reload schema';
commit;
-- END MIGRATION 202612050029_schedule_conflict_guards.sql

-- BEGIN MIGRATION 202612050030_persistent_attendance_and_corrections.sql sha256=27762f4b95f1269d2d12258705bd5a95e306dc0c76a4a8146776dbb2b80aac5e
-- Run after 029. Preserve QR/code across page/app restarts; owner-only corrections.
-- Physical check-ins/IP evidence are never edited or fabricated.
begin;

create table if not exists public.attendance_adjustments (
  occurrence_id uuid not null references public.attendance_occurrences(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  status text not null check (status in ('attended','absent')),
  note text not null default '' check (length(note)<=500),
  adjusted_by uuid not null references public.profiles(id),
  adjusted_at timestamptz not null default clock_timestamp(),
  primary key(occurrence_id,student_id),
  foreign key(occurrence_id,student_id) references public.attendance_occurrence_students(occurrence_id,student_id)
);
create table if not exists public.attendance_adjustment_audit (
  id uuid primary key default gen_random_uuid(),
  occurrence_id uuid not null references public.attendance_occurrences(id),
  student_id uuid not null references public.profiles(id),
  previous_status text not null,
  next_status text not null,
  previous_override text,
  next_override text check(next_override in ('attended','absent')),
  note text not null check(length(note)<=500),
  actor_id uuid not null references public.profiles(id),
  changed_at timestamptz not null default clock_timestamp()
);
alter table public.attendance_adjustments enable row level security;
alter table public.attendance_adjustment_audit enable row level security;
revoke all on public.attendance_adjustments, public.attendance_adjustment_audit from public, anon, authenticated;

-- Private helper. Class-row locking serializes create/retry/rotate for this owner.
create or replace function public.ensure_attendance_session(
  session_room_id text, session_schedule_id uuid, replace_code boolean
) returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.class_schedules; o public.attendance_occurrences;
  r public.campus_rooms; s public.attendance_sessions; instant timestamptz;
  campus_now timestamp; random_bytes bytea; new_code text; attempt integer;
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  select * into c from public.class_schedules where id=session_schedule_id and is_active for update;
  if c.id is null or c.created_by<>auth.uid() then raise exception 'Class not found or not authorized'; end if;
  if c.room_id<>session_room_id then raise exception 'The selected schedule belongs to another room'; end if;
  select * into r from public.campus_rooms where id=c.room_id and is_active;
  if r.id is null then raise exception 'Room not found'; end if;
  instant:=clock_timestamp(); campus_now:=instant at time zone 'Asia/Kuala_Lumpur';
  select * into o from public.attendance_occurrences where schedule_id=c.id and class_date=campus_now::date;
  if o.id is null then
    if extract(isodow from campus_now)<>c.weekday
      or campus_now<campus_now::date+c.starts_at-interval '3 hours'
      or campus_now>=campus_now::date+c.ends_at then
      raise exception 'Attendance code can only be generated from three hours before class until class ends';
    end if;
    insert into public.attendance_occurrences(schedule_id,teacher_id,class_date,title,location,starts_at,ends_at)
    values(c.id,c.created_by,campus_now::date,c.title,r.block||' · '||r.code||' · '||r.name,
      (campus_now::date+c.starts_at) at time zone 'Asia/Kuala_Lumpur',
      (campus_now::date+c.ends_at) at time zone 'Asia/Kuala_Lumpur') returning * into o;
    insert into public.attendance_occurrence_students(occurrence_id,student_id)
    select o.id,e.student_id from public.class_enrollments e join public.profiles p
      on p.id=e.student_id and p.role='student' and p.is_active where e.schedule_id=c.id;
  end if;
  if o.cancelled_at is not null then raise exception 'This class occurrence was cancelled'; end if;
  if instant<o.starts_at-interval '3 hours' or instant>=o.ends_at then
    raise exception 'Attendance code can only be generated from three hours before class until class ends';
  end if;
  select * into s from public.attendance_sessions where occurrence_id=o.id and ended_at is null
    and expires_at>instant order by created_at desc,id limit 1 for update;
  instant:=clock_timestamp();
  if instant>=o.ends_at then raise exception 'Attendance session has expired'; end if;
  if s.id is not null and s.expires_at>instant and not replace_code then
    return to_jsonb(s)||jsonb_build_object('server_now',instant);
  end if;
  update public.attendance_sessions set ended_at=instant where occurrence_id=o.id and ended_at is null;
  for attempt in 1..32 loop
    random_bytes:=pg_catalog.uuid_send(pg_catalog.gen_random_uuid());
    new_code:=lpad(((get_byte(random_bytes,0)*65536+get_byte(random_bytes,1)*256
      +get_byte(random_bytes,2))%1000000)::text,6,'0');
    begin
      -- Existing global UNIQUE(code) also prevents reuse of historical codes.
      insert into public.attendance_sessions(code,created_by,room_id,schedule_id,occurrence_id,
        location,schedule_label,starts_at,expires_at)
      values(new_code,auth.uid(),c.room_id,c.id,o.id,o.location,o.title,instant,o.ends_at) returning * into s;
      return to_jsonb(s)||jsonb_build_object('server_now',clock_timestamp());
    exception when unique_violation then null;
    end;
  end loop;
  raise exception 'Could not allocate attendance code. Try again.';
end $$;
revoke all on function public.ensure_attendance_session(text,uuid,boolean) from public,anon,authenticated;

create or replace function public.create_attendance_session(session_room_id text,session_schedule_id uuid default null)
returns jsonb language sql security definer set search_path='' as $$
  select public.ensure_attendance_session(session_room_id,session_schedule_id,false);
$$;
create or replace function public.rotate_attendance_session(target_schedule_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare room text;
begin
  select room_id into room from public.class_schedules where id=target_schedule_id;
  return public.ensure_attendance_session(room,target_schedule_id,true);
end $$;
create or replace function public.get_active_attendance_sessions()
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  return coalesce((select jsonb_agg(to_jsonb(s)||jsonb_build_object('server_now',statement_timestamp())
    order by s.created_at desc,s.id) from public.attendance_sessions s
    join public.attendance_occurrences o on o.id=s.occurrence_id
    join public.class_schedules c on c.id=o.schedule_id
    where c.created_by=auth.uid() and c.is_active and s.ended_at is null
      and o.cancelled_at is null and statement_timestamp()<least(o.ends_at,s.expires_at)),'[]'::jsonb);
end $$;

-- One authoritative effective status for both teacher reports and student views.
create or replace function public.attendance_effective_status(occurrence uuid,student uuid,instant timestamptz)
returns text language sql stable security definer set search_path='' as $$
  select coalesce((select case
    when o.cancelled_at is not null then case when m.status='attended' or(m.status is null and a.attended)
      then 'attended' else 'cancelled' end
    when m.status is not null then m.status when a.attended then 'attended'
    when not o.roster_complete then 'unknown' when instant<o.ends_at then 'pending' else 'absent' end
    from public.attendance_occurrences o
    left join public.attendance_adjustments m on m.occurrence_id=o.id and m.student_id=student
    cross join lateral(select exists(select 1 from public.attendance_records ar
      join public.attendance_sessions s on s.id=ar.session_id where s.occurrence_id=o.id and ar.student_id=student) attended) a
    where o.id=occurrence),'not_opened');
$$;
revoke all on function public.attendance_effective_status(uuid,uuid,timestamptz) from public,anon,authenticated;

create or replace function public.get_teacher_attendance_report(target_schedule_id uuid,target_date date)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare c public.class_schedules; o public.attendance_occurrences; student_rows jsonb;
  instant timestamptz:=statement_timestamp();
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  select * into c from public.class_schedules where id=target_schedule_id;
  if c.id is null or c.created_by<>auth.uid() then raise exception 'Class not found or not authorized'; end if;
  if target_date is null then raise exception 'Choose a class date'; end if;
  select * into o from public.attendance_occurrences where schedule_id=c.id and class_date=target_date;
  select coalesce(jsonb_agg(jsonb_build_object('student_id',p.id,'full_name',p.full_name,'email',p.email,
    'student_number',p.student_id,'status',public.attendance_effective_status(o.id,p.id,instant),
    'checked_in_at',a.checked_in_at,'reported_ip',host(a.local_ip),'device_name',a.device_name,
    'manual_status',m.status,'adjusted_at',m.adjusted_at,'adjusted_by_name',actor.full_name,'adjustment_note',m.note)
    order by p.full_name,p.id),'[]'::jsonb) into student_rows
  from public.profiles p
  left join public.attendance_adjustments m on m.occurrence_id=o.id and m.student_id=p.id
  left join public.profiles actor on actor.id=m.adjusted_by
  left join lateral(select ar.checked_in_at,ar.local_ip,ar.device_name from public.attendance_records ar
    join public.attendance_sessions s on s.id=ar.session_id where s.occurrence_id=o.id and ar.student_id=p.id
    order by ar.checked_in_at,ar.id limit 1) a on true
  where (o.id is not null and exists(select 1 from public.attendance_occurrence_students os where os.occurrence_id=o.id and os.student_id=p.id))
    or(o.id is null and c.is_active and extract(isodow from target_date)=c.weekday and p.is_active and p.role='student'
      and exists(select 1 from public.class_enrollments e where e.schedule_id=c.id and e.student_id=p.id));
  return jsonb_build_object('schedule_id',c.id,'title',coalesce(o.title,c.title),'class_date',target_date,
    'server_now',instant,'has_occurrence',o.id is not null,'roster_complete',coalesce(o.roster_complete,false),
    'cancelled',o.cancelled_at is not null,'closed',coalesce(instant>=o.ends_at,false),
    'can_adjust',coalesce(instant>=o.starts_at and o.cancelled_at is null,false),
    'scheduled_day',o.id is not null or extract(isodow from target_date)=c.weekday,
    'starts_at',o.starts_at,'ends_at',o.ends_at,'location',o.location,'students',student_rows);
end $$;

create or replace function public.set_student_attendance_status(target_schedule_id uuid,target_date date,
  target_student_id uuid,next_status text,adjustment_note text default '')
returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.class_schedules; o public.attendance_occurrences; previous_override text;
  previous_note text; before_status text; after_status text; note_text text:=trim(coalesce(adjustment_note,''));
  instant timestamptz;
begin
  if auth.uid() is null or not coalesce(public.current_campus_role() in ('staff','admin'),false) then
    raise exception 'Staff access required';
  end if;
  if next_status is null or next_status not in ('attended','absent','automatic') then raise exception 'Choose a valid attendance status'; end if;
  if length(note_text)>500 then raise exception 'Attendance note must be 500 characters or fewer'; end if;
  select * into c from public.class_schedules where id=target_schedule_id for update;
  if c.id is null or c.created_by<>auth.uid() then raise exception 'Class not found or not authorized'; end if;
  -- Do not take FOR UPDATE here: a concurrent scan holds the student advisory
  -- lock and still needs the occurrence FK's KEY SHARE lock. NO KEY UPDATE
  -- protects this row while remaining compatible with that FK check.
  select * into o from public.attendance_occurrences where schedule_id=c.id and class_date=target_date for no key update;
  if o.id is null then raise exception 'Attendance has not been opened for this class date'; end if;
  instant:=clock_timestamp();
  if o.cancelled_at is not null then raise exception 'Cancelled attendance cannot be changed'; end if;
  if instant<o.starts_at then raise exception 'Attendance cannot be changed before class starts'; end if;
  if not exists(select 1 from public.attendance_occurrence_students where occurrence_id=o.id and student_id=target_student_id) then
    raise exception 'Student is not in this class attendance roster';
  end if;
  -- Same lock as check-in: a student cannot race a correction to change its result.
  perform pg_advisory_xact_lock(hashtextextended(o.id::text||':'||target_student_id::text,0));
  select status,note into previous_override,previous_note from public.attendance_adjustments
    where occurrence_id=o.id and student_id=target_student_id;
  if (next_status='automatic' and previous_override is null)
    or(next_status=previous_override and note_text=previous_note) then
    return public.get_teacher_attendance_report(c.id,target_date);
  end if;
  before_status:=public.attendance_effective_status(o.id,target_student_id,instant);
  if next_status='automatic' then
    delete from public.attendance_adjustments where occurrence_id=o.id and student_id=target_student_id;
  else
    insert into public.attendance_adjustments(occurrence_id,student_id,status,note,adjusted_by,adjusted_at)
    values(o.id,target_student_id,next_status,note_text,auth.uid(),instant)
    on conflict(occurrence_id,student_id) do update set status=excluded.status,note=excluded.note,
      adjusted_by=excluded.adjusted_by,adjusted_at=excluded.adjusted_at;
  end if;
  after_status:=public.attendance_effective_status(o.id,target_student_id,instant);
  insert into public.attendance_adjustment_audit(occurrence_id,student_id,previous_status,next_status,
    previous_override,next_override,note,actor_id,changed_at)
  values(o.id,target_student_id,before_status,after_status,previous_override,
    nullif(next_status,'automatic'),note_text,auth.uid(),instant);
  return public.get_teacher_attendance_report(c.id,target_date);
end $$;

create or replace function public.get_student_attendance_today_v2()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare d date:=(statement_timestamp() at time zone 'Asia/Kuala_Lumpur')::date;
begin
  if auth.uid() is null or public.current_campus_role() is distinct from 'student'::public.campus_role then
    raise exception 'Student access required';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object('schedule_id',c.id,'title',coalesce(o.title,c.title),
    'location',o.location,'room_code',r.code,'room_name',r.name,'block',r.block,
    'starts_at',coalesce((o.starts_at at time zone 'Asia/Kuala_Lumpur')::time,c.starts_at),
    'ends_at',coalesce((o.ends_at at time zone 'Asia/Kuala_Lumpur')::time,c.ends_at),
    'attended',a.status='attended','status',a.status,'manual_status',m.status)
    order by coalesce(o.starts_at,(d+c.starts_at) at time zone 'Asia/Kuala_Lumpur'))
    from public.class_schedules c join public.campus_rooms r on r.id=c.room_id
    left join public.attendance_occurrences o on o.schedule_id=c.id and o.class_date=d
    left join public.attendance_adjustments m on m.occurrence_id=o.id and m.student_id=auth.uid()
    cross join lateral(select public.attendance_effective_status(o.id,auth.uid(),statement_timestamp()) status) a
    where(o.id is not null and exists(select 1 from public.attendance_occurrence_students os where os.occurrence_id=o.id and os.student_id=auth.uid()))
      or(o.id is null and c.is_active and c.weekday=extract(isodow from d)
        and exists(select 1 from public.class_enrollments e where e.schedule_id=c.id and e.student_id=auth.uid()))),'[]'::jsonb);
end $$;

create or replace function public.check_in_attendance(
  session_code text, student_device_name text, student_local_ip inet default null
) returns table(session_id uuid, location text, schedule_label text, checked_in_at timestamptz)
language plpgsql security definer set search_path = '' as $$
declare
  s public.attendance_sessions;
  o public.attendance_occurrences;
  instant timestamptz;
begin
  if auth.uid() is null or public.current_campus_role() is distinct from 'student'::public.campus_role then
    raise exception 'Student access required';
  end if;
  if session_code is null or trim(session_code) !~ '^[0-9]{6}$' then
    raise exception 'Attendance session not found';
  end if;
  -- End/rotate and check-in serialize on the same row. Check time AFTER waiting.
  select * into s from public.attendance_sessions a where a.code=trim(session_code) for update;
  if s.id is null or s.ended_at is not null then raise exception 'Attendance session not found'; end if;
  instant := clock_timestamp();
  if instant >= s.expires_at then raise exception 'Attendance session has expired'; end if;
  select * into o from public.attendance_occurrences where id=s.occurrence_id;
  if o.id is null or o.cancelled_at is not null then raise exception 'Attendance session not found'; end if;
  if o.roster_complete then
    if not exists(select 1 from public.attendance_occurrence_students
      where occurrence_id=o.id and student_id=auth.uid()) then
      raise exception 'You are not enrolled in this class';
    end if;
  elsif not exists(select 1 from public.class_enrollments where schedule_id=o.schedule_id and student_id=auth.uid()) then
    -- An already open legacy session can finish, but never acquires a false denominator.
    raise exception 'You are not enrolled in this class';
  end if;
  if instant < o.starts_at or instant >= o.ends_at then
    raise exception 'Students can only check in during the scheduled class time';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(o.id::text || ':' || auth.uid()::text,0));
  if exists(select 1 from public.attendance_adjustments where occurrence_id=o.id and student_id=auth.uid()) then
    raise exception 'Attendance was set by your teacher. Contact them to change it.';
  end if;
  if exists(select 1 from public.attendance_records a join public.attendance_sessions x on x.id=a.session_id
    where x.occurrence_id=o.id and a.student_id=auth.uid()) then
    raise exception 'Attendance already recorded';
  end if;
  insert into public.attendance_occurrence_students values(o.id,auth.uid()) on conflict do nothing;
  insert into public.attendance_records(session_id,student_id,occurrence_id,device_name,local_ip,checked_in_at)
  values(s.id,auth.uid(),o.id,left(coalesce(nullif(trim(student_device_name),''),'Unknown device'),120),student_local_ip,instant);
  return query select s.id,s.location,s.schedule_label,instant;
end $$;

revoke all on function public.rotate_attendance_session(uuid),public.get_active_attendance_sessions(),
  public.set_student_attendance_status(uuid,date,uuid,text,text) from public,anon;
grant execute on function public.rotate_attendance_session(uuid),public.get_active_attendance_sessions(),
  public.set_student_attendance_status(uuid,date,uuid,text,text) to authenticated;
notify pgrst,'reload schema';
commit;
-- END MIGRATION 202612050030_persistent_attendance_and_corrections.sql

-- BEGIN MIGRATION 202612050031_unified_read_state.sql sha256=2671c6c53ed8fe02465db2c4568d55bb272e66fd56cee268fc8698252e14e9d3
begin;

-- Version every content edit, including dashboard SQL edits outside the RPC.
create or replace function public.version_announcement_content()
returns trigger language plpgsql set search_path = '' as $$
begin
  if (new.title, new.message, new.priority) is distinct from (old.title, old.message, old.priority) then
    new.updated_at := greatest(clock_timestamp(), old.updated_at + interval '1 microsecond');
  else
    new.updated_at := old.updated_at;
  end if;
  return new;
end;
$$;
drop trigger if exists version_announcement_content on public.announcements;
create trigger version_announcement_content before update on public.announcements
for each row execute function public.version_announcement_content();

-- One transaction acknowledges the displayed announcement version and its badge.
-- The row lock serializes this operation with edits, so an old modal cannot
-- acknowledge a newer correction published while it was open.
create or replace function public.mark_announcement_version_read(
  target_announcement_id uuid,
  expected_updated_at timestamptz default null
)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  item public.announcements;
  caller uuid := (select auth.uid());
begin
  if caller is null or public.current_campus_role() is null then
    raise exception 'Active campus account required';
  end if;
  select * into item from public.announcements
  where id = target_announcement_id and is_active and published_at <= now()
    and (expires_at is null or expires_at > now()) for update;
  if not found then raise exception 'Announcement is no longer available'; end if;
  if expected_updated_at is not null and item.updated_at <> expected_updated_at then
    return false;
  end if;
  insert into public.announcement_reads(announcement_id, user_id, read_at)
  values (item.id, caller, greatest(clock_timestamp(), item.updated_at))
  on conflict (announcement_id, user_id) do update set read_at = excluded.read_at;
  update public.in_app_notifications set is_read = true
  where recipient_id = caller and kind = 'announcement' and entity_id = item.id;
  return true;
end;
$$;

create or replace function public.mark_announcement_read(target_announcement_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.mark_announcement_version_read(target_announcement_id, null);
end;
$$;

create or replace function public.mark_notification_read(target_notification_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare notice public.in_app_notifications;
begin
  if public.current_campus_role() is null then raise exception 'Active campus account required'; end if;
  -- Do not lock the notification before the announcement (same lock order as edits).
  select * into notice from public.in_app_notifications
  where id = target_notification_id and recipient_id = (select auth.uid());
  if not found then return; end if;
  if notice.kind = 'announcement' then
    perform public.mark_announcement_version_read(notice.entity_id, null);
  else
    update public.in_app_notifications set is_read = true
    where id = notice.id and recipient_id = (select auth.uid());
  end if;
end;
$$;

-- Only notifications for messages actually loaded by the active chat are sent.
-- Notifications arriving after this bounded request remain unread.
create or replace function public.mark_visible_chat_notifications_read(target_notification_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
begin
  if public.current_campus_role() is null then raise exception 'Active campus account required'; end if;
  if cardinality(target_notification_ids) > 500 then raise exception 'Too many notifications'; end if;
  update public.in_app_notifications set is_read = true
  where id = any(target_notification_ids) and recipient_id = (select auth.uid())
    and kind in ('community_message', 'direct_message') and not is_read;
end;
$$;

-- Keep legacy clients safe: this RPC may acknowledge chats, never announcements.
create or replace function public.mark_chat_notifications_read(
  notification_kind text, target_conversation_id uuid default null
)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if public.current_campus_role() is null then raise exception 'Active campus account required'; end if;
  if notification_kind not in ('community_message', 'direct_message') then
    raise exception 'Chat notification kind required';
  end if;
  if notification_kind = 'direct_message' and target_conversation_id is null then
    raise exception 'Conversation required';
  end if;
  update public.in_app_notifications set is_read = true
  where recipient_id = (select auth.uid()) and kind = notification_kind
    and (notification_kind = 'community_message' or conversation_id = target_conversation_id);
end;
$$;

-- Editing content is a new unread version. Metadata-only updates do not
-- resurrect a badge. Retiring / expiring a notice removes it from the feed.
create or replace function public.notify_announcement()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    delete from public.in_app_notifications where kind = 'announcement' and entity_id = old.id;
    return old;
  end if;
  if tg_op = 'UPDATE' then
    if (new.title, new.message, new.priority) is not distinct from (old.title, old.message, old.priority) then
      return new;
    end if;
    delete from public.announcement_reads where announcement_id = new.id;
    update public.in_app_notifications set title = new.title,
      body = left(new.message, 180), is_read = false
    where kind = 'announcement' and entity_id = new.id;
  end if;
  insert into public.in_app_notifications(recipient_id, kind, title, body, entity_id)
  select p.id, 'announcement', new.title, left(new.message, 180), new.id
  from public.profiles p where p.is_active and p.role = 'student'
    and not exists (select 1 from public.in_app_notifications n
      where n.recipient_id = p.id and n.kind = 'announcement' and n.entity_id = new.id);
  return new;
end;
$$;

-- Canonical, recipient-scoped feed for every surface, including contact badges.
-- Resolved topics and unavailable/expired entities cannot contribute red dots.
create or replace function public.get_my_notifications(
  before_created_at timestamptz default null, before_id uuid default null
)
returns setof public.in_app_notifications
language sql stable security definer set search_path = '' as $$
  select n.* from public.in_app_notifications n
  where n.recipient_id = (select auth.uid()) and not n.is_read
    and public.current_campus_role() is not null
    and (before_created_at is null or (n.created_at, n.id) < (before_created_at, before_id))
    and (n.kind <> 'announcement' or exists (
      select 1 from public.announcements a where a.id = n.entity_id and a.is_active
        and a.published_at <= now() and (a.expires_at is null or a.expires_at > now())))
    and (n.kind <> 'direct_message' or exists (
      select 1 from public.direct_conversations c where c.id = n.conversation_id and c.status = 'open'
        and (c.student_id = (select auth.uid()) or c.staff_id = (select auth.uid()))))
    and (n.kind <> 'community_message' or (public.current_campus_role() in ('student','admin') and exists (
      select 1 from public.community_messages m where m.id = n.entity_id)))
  order by n.created_at desc, n.id;
$$;

-- Old receipts predating a content version cannot acknowledge that version.
delete from public.announcement_reads r using public.announcements a
where a.id = r.announcement_id and r.read_at < a.updated_at;

-- Repair older clients' partially completed announcement writes, in both
-- directions. Edits already reset is_read and delete receipts in migration 7.
insert into public.announcement_reads(announcement_id, user_id, read_at)
select distinct n.entity_id, n.recipient_id, now()
from public.in_app_notifications n join public.announcements a on a.id = n.entity_id
where n.kind = 'announcement' and n.is_read
on conflict (announcement_id, user_id) do nothing;

update public.in_app_notifications n set is_read = true
from public.announcement_reads r
where n.kind = 'announcement' and n.entity_id = r.announcement_id
  and n.recipient_id = r.user_id and not n.is_read;

update public.in_app_notifications n set is_read = true
from public.direct_conversations c where n.kind = 'direct_message'
  and n.conversation_id = c.id and c.status = 'resolved' and not n.is_read;

revoke all on function public.mark_announcement_version_read(uuid,timestamptz) from public;
revoke all on function public.mark_visible_chat_notifications_read(uuid[]) from public;
revoke all on function public.get_my_notifications(timestamptz,uuid) from public;
grant execute on function public.mark_announcement_version_read(uuid,timestamptz) to authenticated;
grant execute on function public.mark_visible_chat_notifications_read(uuid[]) to authenticated;
grant execute on function public.get_my_notifications(timestamptz,uuid) to authenticated;

-- Contact badges use exactly the same eligible notification set as the shell.
create or replace function public.list_chat_contacts()
returns table (
  id uuid,
  full_name text,
  email text,
  avatar_path text,
  role text,
  unread_count bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  caller_id uuid := (select auth.uid());
  caller_role public.campus_role := public.current_campus_role();
begin
  if caller_role = 'student' then
    return query
    select
      profile.id,
      profile.full_name,
      profile.email,
      profile.avatar_path,
      profile.role::text,
      count(notification.id)::bigint as unread_count
    from public.profiles as profile
    left join public.direct_conversations as conversation
      on conversation.student_id = caller_id
      and conversation.staff_id = profile.id
    left join public.get_my_notifications() as notification
      on notification.conversation_id = conversation.id
      and notification.recipient_id = caller_id
      and notification.kind = 'direct_message'
      and not notification.is_read
    where profile.role = 'staff' and profile.is_active
    group by profile.id, profile.full_name, profile.email,
      profile.avatar_path, profile.role
    order by profile.full_name;
  elsif caller_role = 'staff' then
    return query
    select
      profile.id,
      profile.full_name,
      profile.email,
      profile.avatar_path,
      profile.role::text,
      count(notification.id)::bigint as unread_count
    from public.profiles as profile
    left join public.direct_conversations as conversation
      on conversation.staff_id = caller_id
      and conversation.student_id = profile.id
    left join public.get_my_notifications() as notification
      on notification.conversation_id = conversation.id
      and notification.recipient_id = caller_id
      and notification.kind = 'direct_message'
      and not notification.is_read
    where profile.role = 'student' and profile.is_active
    group by profile.id, profile.full_name, profile.email,
      profile.avatar_path, profile.role
    order by profile.full_name;
  elsif caller_role = 'admin' then
    return;
  else
    raise exception 'Active campus account required';
  end if;
end;
$$;

-- Let the content-change trigger own receipt invalidation.
create or replace function public.update_announcement(
  target_announcement_id uuid,
  announcement_title text,
  announcement_message text,
  announcement_priority text
)
returns public.announcements
language plpgsql
security definer
set search_path = ''
as $$
declare
  changed_announcement public.announcements;
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;
  if char_length(trim(announcement_title)) not between 3 and 120 or
      char_length(trim(announcement_message)) not between 3 and 1200 then
    raise exception 'Announcement title or message is invalid';
  end if;
  if announcement_priority not in ('normal', 'important', 'urgent') then
    raise exception 'Invalid announcement priority';
  end if;

  update public.announcements
  set title = trim(announcement_title),
      message = trim(announcement_message),
      priority = announcement_priority,
      updated_at = now()
  where id = target_announcement_id
    and is_active
  returning * into changed_announcement;

  if changed_announcement.id is null then
    raise exception 'Announcement not found';
  end if;

  return changed_announcement;
end;
$$;


-- Acknowledged notifications waiting for Cron must not be pushed later.
create or replace function public.cancel_acknowledged_push()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.is_read and not old.is_read then
    update public.notification_push_queue set delivered_at = now(), claimed_until = null,
      last_error = 'Acknowledged before delivery'
    where notification_id = new.id and delivered_at is null;
  end if;
  return new;
end;
$$;
drop trigger if exists cancel_acknowledged_push on public.in_app_notifications;
create trigger cancel_acknowledged_push after update of is_read on public.in_app_notifications
for each row execute function public.cancel_acknowledged_push();
update public.notification_push_queue q set delivered_at = now(), claimed_until = null,
  last_error = 'Acknowledged before delivery'
from public.in_app_notifications n
where n.id = q.notification_id and n.is_read and q.delivered_at is null;

create or replace function public.get_unread_announcements()
returns table (
  id uuid,
  title text,
  message text,
  priority text,
  published_at timestamptz,
  updated_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    announcement.id,
    announcement.title,
    announcement.message,
    announcement.priority,
    announcement.published_at,
    announcement.updated_at
  from public.announcements as announcement
  where public.current_campus_role() is not null and announcement.is_active
    and announcement.published_at <= now()
    and (announcement.expires_at is null or announcement.expires_at > now())
    and not exists (
      select 1 from public.announcement_reads as read_receipt
      where read_receipt.announcement_id = announcement.id
        and read_receipt.user_id = (select auth.uid())
        and read_receipt.read_at >= announcement.updated_at
    )
  order by
    case announcement.priority
      when 'urgent' then 0
      when 'important' then 1
      else 2
    end,
    announcement.published_at desc;
$$;


commit;
-- END MIGRATION 202612050031_unified_read_state.sql

-- BEGIN MIGRATION 202612080032_cancel_room_bookings.sql sha256=4c6d9c73d5d623a239a5830f15bd6ac600a0490777fc199bbcc1f25c0450e739
begin;

-- The existing SELECT policy is intentionally broader for Staff. Cancellation
-- is owner-only for every role and never grants direct table UPDATE/DELETE.
create or replace function public.get_my_room_booking_history()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare caller uuid := auth.uid(); instant timestamptz := statement_timestamp();
begin
  if caller is null or public.current_campus_role() is null then
    raise exception 'Active campus account required';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
    'id', b.id, 'starts_at', b.starts_at, 'ends_at', b.ends_at,
    'status', b.status, 'can_cancel', b.status = 'confirmed' and b.starts_at > instant,
    'campus_rooms', jsonb_build_object('block', r.block, 'code', r.code, 'name', r.name)
  ) order by b.starts_at desc, b.id)
  from public.room_bookings b join public.campus_rooms r on r.id = b.room_id
  where b.user_id = caller), '[]'::jsonb);
end;
$$;

create or replace function public.cancel_room_booking(target_booking_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare caller uuid := auth.uid(); item public.room_bookings; target_room text;
begin
  if caller is null or public.current_campus_role() is null then
    raise exception 'Active campus account required';
  end if;
  select room_id into target_room from public.room_bookings
  where id = target_booking_id and user_id = caller;
  if not found then raise exception 'Booking not found or not owned by you'; end if;
  -- Same lock and order as both create_room_booking entry points. A waiting
  -- creation sees the released slot only after the cancellation commits.
  perform pg_advisory_xact_lock(hashtextextended(target_room, 0));
  select * into item from public.room_bookings
  where id = target_booking_id and user_id = caller for update;
  if not found then raise exception 'Booking not found or not owned by you'; end if;
  if item.status = 'cancelled' then return; end if; -- Safe retry after lost response.
  -- Read wall time AFTER waiting for locks; a transaction started earlier must
  -- not cancel a class-time booking after its actual start.
  if item.starts_at <= clock_timestamp() then
    raise exception 'Only bookings that have not started can be cancelled';
  end if;
  update public.room_bookings set status = 'cancelled' where id = item.id;
  -- Migration020's status trigger deletes the reminder and cascades the queue.
end;
$$;

-- Serialize each reminder insert with cancellation. The previous INSERT/SELECT
-- could read a pre-cancellation snapshot and recreate a deleted reminder later.
create or replace function public.enqueue_due_booking_reminders()
returns integer language plpgsql security definer set search_path = '' as $$
declare item record; inserted_count integer := 0; affected integer;
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'Service role required';
  end if;
  update public.notification_push_queue q set delivered_at = now(), claimed_until = null
  from public.in_app_notifications n join public.room_bookings b on b.id = n.entity_id
  where q.notification_id = n.id and n.kind = 'booking_reminder'
    and q.delivered_at is null and (b.status <> 'confirmed' or b.starts_at <= clock_timestamp());
  for item in
    select b.id, b.user_id, b.starts_at, r.name
    from public.room_bookings b join public.campus_rooms r on r.id = b.room_id
    join public.profiles p on p.id = b.user_id
    where b.status = 'confirmed' and p.is_active
      and b.starts_at > clock_timestamp()
      and b.starts_at <= clock_timestamp() + interval '30 minutes'
    order by b.id for update of b skip locked
  loop
    if item.starts_at <= clock_timestamp() then continue; end if;
    insert into public.in_app_notifications(recipient_id, kind, title, body, entity_id)
    values(item.user_id, 'booking_reminder', 'Booking starts soon',
      item.name || ' starts at ' || to_char(item.starts_at at time zone 'Asia/Kuala_Lumpur',
      'HH12:MI AM') || ' (campus time).', item.id)
    on conflict (recipient_id, entity_id) where kind = 'booking_reminder' do nothing;
    get diagnostics affected = row_count;
    inserted_count := inserted_count + affected;
  end loop;
  return inserted_count;
end;
$$;

delete from public.in_app_notifications n using public.room_bookings b
where n.kind = 'booking_reminder' and n.entity_id = b.id and b.status = 'cancelled';

revoke all on function public.get_my_room_booking_history() from public, anon;
revoke all on function public.cancel_room_booking(uuid) from public, anon;
revoke all on function public.enqueue_due_booking_reminders() from public, anon, authenticated;
grant execute on function public.get_my_room_booking_history(), public.cancel_room_booking(uuid) to authenticated;
grant execute on function public.enqueue_due_booking_reminders() to service_role;

commit;
-- END MIGRATION 202612080032_cancel_room_bookings.sql

-- BEGIN MIGRATION 202612100033_maintenance_report_mutations.sql sha256=174318871b68ff894398718cf209955051863c4f998bf803b1efc4b838b4ef6d
begin;

-- Only the active report owner may edit/remove a submitted report. Locking the
-- row serializes these actions with facilities status changes.
create or replace function public.update_maintenance_request(
  target_request_id uuid, request_location text, request_description text,
  request_photo_path text default null
) returns void language plpgsql security definer set search_path = '' as $$
declare item public.maintenance_requests; caller uuid := auth.uid();
begin
  if caller is null or public.current_campus_role() is null then
    raise exception 'Active campus account required';
  end if;
  if request_location is null or length(trim(request_location)) not between 2 and 160
    or request_description is null or length(trim(request_description)) not between 3 and 1200 then
    raise exception 'Enter a location (2-160 characters) and description (3-1200 characters)';
  end if;
  select * into item from public.maintenance_requests
  where id = target_request_id and student_id = caller for update;
  if not found then raise exception 'Report not found or not owned by you'; end if;
  if item.status <> 'submitted' then
    raise exception 'This report is already being handled and cannot be edited or deleted';
  end if;
  -- Keep existing attachments unless a valid owner-scoped path is supplied.
  if request_photo_path is not null and request_photo_path is distinct from item.photo_path
    and split_part(request_photo_path, '/', 1) <> caller::text then
    raise exception 'Photo must belong to your account';
  end if;
  update public.maintenance_requests set location = trim(request_location),
    description = trim(request_description), photo_path = coalesce(nullif(trim(request_photo_path), ''), item.photo_path)
  where id = item.id;
end;
$$;

create or replace function public.delete_maintenance_request(target_request_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare item public.maintenance_requests;
begin
  if auth.uid() is null or public.current_campus_role() is null then
    raise exception 'Active campus account required';
  end if;
  select * into item from public.maintenance_requests
  where id = target_request_id and student_id = auth.uid() for update;
  if not found then raise exception 'Report not found or not owned by you'; end if;
  if item.status <> 'submitted' then
    raise exception 'This report is already being handled and cannot be edited or deleted';
  end if;
  delete from public.maintenance_requests where id = item.id;
end;
$$;

revoke all on function public.update_maintenance_request(uuid,text,text,text) from public, anon;
revoke all on function public.delete_maintenance_request(uuid) from public, anon;
grant execute on function public.update_maintenance_request(uuid,text,text,text),
  public.delete_maintenance_request(uuid) to authenticated;

create or replace function public.update_maintenance_request_status(target_request_id uuid, next_status text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or public.current_campus_role() is null
    or public.current_campus_role() not in ('staff','admin') then
    raise exception 'Staff access required';
  end if;
  if next_status is null or next_status not in ('submitted','assigned','progress','resolved') then
    raise exception 'Invalid maintenance status';
  end if;
  update public.maintenance_requests set status = next_status where id = target_request_id;
  if not found then raise exception 'Maintenance request not found'; end if;
end;
$$;
revoke all on function public.update_maintenance_request_status(uuid,text) from public, anon;
grant execute on function public.update_maintenance_request_status(uuid,text) to authenticated;

commit;
-- END MIGRATION 202612100033_maintenance_report_mutations.sql
