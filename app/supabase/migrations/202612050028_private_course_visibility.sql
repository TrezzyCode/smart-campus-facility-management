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
