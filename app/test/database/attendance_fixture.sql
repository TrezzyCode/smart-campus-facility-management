-- Test identities only; this file is NEVER run against the hosted project.
insert into auth.users select ('00000000-0000-0000-0000-' || lpad(i::text,12,'0'))::uuid from generate_series(1,7) i;
insert into public.profiles(id,email,full_name,role,is_active)
select id,'fixture' || right(id::text,1) || '@example.test','Fixture ' || right(id::text,1),
  case right(id::text,1) when '1' then 'staff' when '2' then 'staff' when '6' then 'admin' else 'student' end::public.campus_role,
  right(id::text,1)<>'7' from auth.users;
insert into public.campus_rooms(id,block,code,name,capacity) values('TEST','Test block','Test room','Test room',20);
insert into public.class_schedules(id,title,room_id,weekday,starts_at,ends_at,created_by)
select ('10000000-0000-0000-0000-' || lpad(i::text,12,'0'))::uuid,'Fixture class ' || i,'TEST',
  extract(isodow from now() at time zone 'Asia/Kuala_Lumpur'),time '00:00',time '23:59:59',
  '00000000-0000-0000-0000-000000000001'::uuid from generate_series(1,3) i;
insert into public.class_enrollments(schedule_id,student_id,enrolled_by)
select c.id,p.id,c.created_by from public.class_schedules c cross join public.profiles p where right(p.id::text,1) in ('3','4');
-- Yesterday's legacy class contains duplicate records across two old codes.
insert into public.attendance_sessions(id,code,created_by,schedule_id,room_id,location,schedule_label,starts_at,expires_at)
select ('20000000-0000-0000-0000-' || lpad(i::text,12,'0'))::uuid,'00000'||i,
 '00000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000003','TEST','Legacy room','Legacy class',
 now()-interval '1 day',now()-interval '23 hours' from generate_series(1,2) i;
insert into public.attendance_records(session_id,student_id,device_name,local_ip)
select id,'00000000-0000-0000-0000-000000000003','Legacy fixture','192.168.1.12' from public.attendance_sessions;

create function public.test_assert(ok boolean, label text) returns void language plpgsql as $$
begin if ok is distinct from true then raise exception 'ASSERTION FAILED: %',label; end if;
raise notice 'PASS: %',label; end $$;
create function public.test_error(command text, expected text) returns void language plpgsql as $$
begin
  begin execute command;
  exception when others then
    if position(expected in sqlerrm)>0 then raise notice 'PASS rejected: %',expected; return; end if;
    raise;
  end;
  raise exception 'Expected rejection: %',expected;
end $$;
