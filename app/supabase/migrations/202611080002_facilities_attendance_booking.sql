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
