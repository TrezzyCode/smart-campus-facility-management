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
