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

