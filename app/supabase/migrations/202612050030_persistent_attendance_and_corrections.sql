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
