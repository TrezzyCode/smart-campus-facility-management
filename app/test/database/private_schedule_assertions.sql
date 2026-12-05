-- Creator + assigned students only. Admin has the same course privacy boundary.
\set owner '00000000-0000-0000-0000-000000000001'
\set other_staff '00000000-0000-0000-0000-000000000002'
\set student '00000000-0000-0000-0000-000000000003'
\set admin '00000000-0000-0000-0000-000000000006'
\set course '10000000-0000-0000-0000-000000000001'
select (now() at time zone 'Asia/Kuala_Lumpur')::date as today,
 (extract(isodow from now() at time zone 'Asia/Kuala_Lumpur')::integer % 7 + 1) as free_weekday \gset
set role authenticated;
select set_config('request.jwt.claim.sub',:'owner',false);
select public.test_assert((select count(*)=3 and bool_and(can_manage) from public.list_visible_class_schedules()),'creator sees and manages own active courses');
select public.test_assert((select count(*)=3 from public.class_schedules),'creator direct RLS reads own courses');
select public.test_assert((select count(*)=6 from public.class_enrollments),'creator reads own roster');
select set_config('request.jwt.claim.sub',:'other_staff',false);
select public.test_assert((select count(*)=0 from public.list_visible_class_schedules()),'unrelated Staff cannot see courses including All days source');
select public.test_assert((select count(*)=0 from public.class_schedules),'unrelated Staff direct table read blocked');
select public.test_assert((select count(*)=0 from public.class_enrollments),'unrelated Staff enrollment rows hidden');
select public.test_assert(jsonb_array_length(public.list_teacher_attendance_courses())=0,'unrelated Staff attendance courses hidden');
select public.test_error(format('select public.get_schedule_student_ids(%L)',:'course'),'not authorized');
select public.test_error(format('select public.get_teacher_attendance_report(%L,%L)',:'course',:'today'),'not authorized');
select public.test_error(format('select public.delete_class_schedule(%L)',:'course'),'not authorized');
select public.test_error(format('select public.create_attendance_session_for_schedule(%L)',:'course'),'own class');

select set_config('request.jwt.claim.sub',:'admin',false);
select public.test_assert((select count(*)=0 from public.list_visible_class_schedules()),'unrelated Admin has no timetable override');
select public.test_assert((select count(*)=0 from public.class_schedules),'unrelated Admin direct course read blocked');
select public.test_assert((select count(*)=0 from public.class_enrollments),'unrelated Admin enrollment read blocked');
select public.test_assert((select count(*)=0 from public.attendance_sessions),'unrelated Admin cannot read QR codes');
select public.test_assert((select count(*)=0 from public.attendance_records),'unrelated Admin cannot read attendance or IP');
select public.test_assert(jsonb_array_length(public.list_teacher_attendance_courses())=0,'unrelated Admin attendance course list empty');
select public.test_error(format('select public.get_teacher_attendance_report(%L,%L)',:'course',:'today'),'not authorized');
select public.test_error(format('select public.get_schedule_student_ids(%L)',:'course'),'not authorized');
select public.test_error(format('select public.delete_class_schedule(%L)',:'course'),'not authorized');
select public.test_error(format('select public.update_class_schedule_with_students(%L,''Denied'',''TEST'',1::smallint,''09:00''::time,''10:00''::time,array[%L::uuid])',:'course',:'student'),'not authorized');
select public.test_error(format('select public.create_attendance_session_for_schedule(%L)',:'course'),'own class');
select public.test_error('select public.end_attendance_session(''20000000-0000-0000-0000-000000000001'')','not authorized');

select set_config('request.jwt.claim.sub',:'student',false);
select public.test_assert((select count(*)=3 and not bool_or(can_manage) from public.list_visible_class_schedules()),'assigned student sees courses without management');
select public.test_assert((select count(*)=3 from public.class_schedules),'assigned student direct RLS access works');
select public.test_assert((select count(*)=3 from public.class_enrollments),'student only sees own enrollment rows');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
select public.test_assert((select count(*)=0 from public.list_visible_class_schedules()),'unassigned student RPC hidden');
select public.test_assert((select count(*)=0 from public.class_schedules),'unassigned student direct read hidden');
select public.test_assert((select count(*)=0 from public.class_enrollments),'unassigned student roster hidden');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000007',false);
select public.test_assert((select count(*)=0 from public.list_visible_class_schedules()),'inactive student sees no courses');
reset role;

-- Actual Admin-created course: creator and selected student see it, other Admin
-- and Staff must be rejected. Extra Admin is only a local fixture identity.
insert into auth.users values('00000000-0000-0000-0000-000000000008');
insert into public.profiles(id,email,full_name,role) values('00000000-0000-0000-0000-000000000008','admin8@example.test','Other Admin','admin');
insert into public.campus_rooms(id,block,code,name,capacity) values('PRIVATE','Test','Private room','Private room',20);
set role authenticated;
select set_config('request.jwt.claim.sub',:'admin',false);
select (public.create_class_schedule_with_students('Private Admin course','PRIVATE',:free_weekday::smallint,'09:00'::time,'10:00'::time,array[:'student'::uuid])).id as admin_course \gset
select public.test_assert((select count(*)=1 and bool_and(can_manage) from public.list_visible_class_schedules()),'Admin creator only sees own new course');
select public.test_assert(jsonb_array_length(public.list_teacher_attendance_courses())=1,'Admin own attendance panel available');
select public.test_assert(public.get_teacher_attendance_report(:'admin_course',:'today')->>'schedule_id'=:'admin_course','Admin own report available');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000008',false);
select public.test_assert((select count(*)=0 from public.list_visible_class_schedules()),'second Admin cannot see first Admin course');
select public.test_assert((select count(*)=0 from public.class_enrollments),'second Admin cannot read first Admin student IDs');
select public.test_error(format('select public.get_teacher_attendance_report(%L,%L)',:'admin_course',:'today'),'not authorized');
select set_config('request.jwt.claim.sub',:'owner',false);
select public.test_assert(not exists(select 1 from public.list_visible_class_schedules() where id=:'admin_course'),'Staff cannot see Admin private course');
select set_config('request.jwt.claim.sub',:'student',false);
select public.test_assert(exists(select 1 from public.list_visible_class_schedules() where id=:'admin_course'),'assigned student sees Admin course');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
select public.test_assert(not exists(select 1 from public.list_visible_class_schedules() where id=:'admin_course'),'unassigned student cannot see Admin course');
select set_config('request.jwt.claim.sub',:'admin',false);
select public.delete_class_schedule(:'admin_course');
select public.test_assert((select count(*)=0 from public.list_visible_class_schedules()),'archived own course hidden in Schedule');
select public.test_assert(jsonb_array_length(public.list_teacher_attendance_courses())=1,'creator can review own archived course');
reset role;
delete from public.class_schedules where id=:'admin_course';
delete from public.campus_rooms where id='PRIVATE';
delete from public.profiles where id='00000000-0000-0000-0000-000000000008';
delete from auth.users where id='00000000-0000-0000-0000-000000000008';

update public.profiles set is_active=false where id=:'owner';
set role authenticated;
select set_config('request.jwt.claim.sub',:'owner',false);
select public.test_assert((select count(*)=0 from public.class_schedules),'inactive creator cannot read own timetable');
select public.test_assert((select count(*)=0 from public.class_enrollments),'inactive creator cannot read own roster');
reset role;
update public.profiles set is_active=true where id=:'owner';
select public.test_assert(not has_function_privilege('anon','public.list_visible_class_schedules()','EXECUTE'),'anonymous timetable RPC revoked');
