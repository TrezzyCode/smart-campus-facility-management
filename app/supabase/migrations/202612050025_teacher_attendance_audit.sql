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
