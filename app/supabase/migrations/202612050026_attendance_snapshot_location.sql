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
