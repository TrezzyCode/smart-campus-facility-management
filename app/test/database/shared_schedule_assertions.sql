-- HISTORICAL 027 expectations, superseded by private_schedule_assertions.sql.
-- Not executed by the current runner; do not use as the current privacy contract.
-- Run before attendance tests mutate/archive fixtures. Real authenticated RLS.
set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
select public.test_assert((select count(*)=3 from public.list_visible_class_schedules()),'another Staff sees all active schedules');
select public.test_assert((select count(*)=3 from public.class_schedules),'direct RLS lets another Staff read shared timetable');
select public.test_assert(not exists(select 1 from public.list_visible_class_schedules() where can_manage),'viewing others classes does not grant Staff editing');
select public.test_assert(jsonb_array_length(public.list_teacher_attendance_courses())=0,'shared timetable does not expose private attendance rosters');
select public.test_error('select public.delete_class_schedule(''10000000-0000-0000-0000-000000000001'')','not authorized');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000006',false);
select public.test_assert((select count(*)=3 and bool_and(can_manage) from public.list_visible_class_schedules()),'Admin sees and manages all active schedules');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
select public.test_assert((select count(*)=3 and bool_and(can_manage) from public.list_visible_class_schedules()),'creator retains management rights');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
select public.test_assert((select count(*)=3 from public.list_visible_class_schedules()),'enrolled student sees assigned schedules');
select public.test_assert(not exists(select 1 from public.list_visible_class_schedules() where can_manage),'student has no management controls');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
select public.test_assert((select count(*)=0 from public.list_visible_class_schedules()),'unassigned student cannot read schedule RPC');
select public.test_assert((select count(*)=0 from public.class_schedules),'unassigned student cannot bypass RPC through direct table reads');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000007',false);
select public.test_assert((select count(*)=0 from public.list_visible_class_schedules()),'inactive account sees no schedules');
reset role;
update public.profiles set is_active=false where id='00000000-0000-0000-0000-000000000002';
set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
select public.test_assert((select count(*)=0 from public.class_schedules),'inactive Staff cannot read timetable directly');
select public.test_assert((select count(*)=0 from public.list_visible_class_schedules()),'inactive Staff cannot read timetable RPC');
reset role;
update public.profiles set is_active=true where id='00000000-0000-0000-0000-000000000002';
select public.test_assert(not has_function_privilege('anon','public.list_visible_class_schedules()','EXECUTE'),'anonymous timetable RPC revoked');

-- Admin-created schedules must also be shared; no identity-specific branch.
insert into public.class_schedules(id,title,room_id,weekday,starts_at,ends_at,created_by)
values('10000000-0000-0000-0000-000000000004','Admin fixture','TEST',1,'09:00','10:00','00000000-0000-0000-0000-000000000006');
set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
select public.test_assert(exists(select 1 from public.list_visible_class_schedules() where title='Admin fixture' and not can_manage),'Staff sees Admin-created course without ownership');
reset role;
update public.class_schedules set is_active=false where id='10000000-0000-0000-0000-000000000004';
set role authenticated;
select public.test_assert(not exists(select 1 from public.list_visible_class_schedules() where title='Admin fixture'),'archived courses disappear from shared timetable');
reset role;
-- No attendance references for this fixture, safe to remove only the test row.
delete from public.class_schedules where id='10000000-0000-0000-0000-000000000004';

-- Exercise real create RPCs, not just pre-existing fixture reads.
insert into public.campus_rooms(id,block,code,name,capacity) values('SHARED','Test','Shared room','Shared room',20);
set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
select (public.create_class_schedule_with_students('Staff-created shared course','SHARED',1::smallint,'09:00'::time,'10:00'::time,
  array['00000000-0000-0000-0000-000000000003'::uuid])).id as staff_created_id \gset
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
select public.test_assert(exists(select 1 from public.list_visible_class_schedules() where id=:'staff_created_id' and not can_manage),'new Staff RPC-created course visible to another Staff');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000006',false);
select public.test_assert(exists(select 1 from public.list_visible_class_schedules() where id=:'staff_created_id' and can_manage),'new Staff course visible to Admin');
select (public.create_class_schedule_with_students('Admin-created shared course','SHARED',1::smallint,'10:00'::time,'11:00'::time,
  array['00000000-0000-0000-0000-000000000003'::uuid])).id as admin_created_id \gset
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
select public.test_assert(exists(select 1 from public.list_visible_class_schedules() where id=:'admin_created_id' and not can_manage),'new Admin RPC-created course visible to Staff');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
select public.test_assert((select count(*)=2 from public.list_visible_class_schedules() where id in (:'staff_created_id',:'admin_created_id')),'assigned student sees both newly created classes');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
select public.test_assert(not exists(select 1 from public.list_visible_class_schedules() where id in (:'staff_created_id',:'admin_created_id')),'unassigned student cannot see new shared Staff timetable entries');
reset role;
delete from public.class_schedules where id in (:'staff_created_id',:'admin_created_id');
delete from public.campus_rooms where id='SHARED';
