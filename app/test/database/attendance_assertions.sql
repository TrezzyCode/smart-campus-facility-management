\set teacher '00000000-0000-0000-0000-000000000001'
\set other_teacher '00000000-0000-0000-0000-000000000002'
\set student '00000000-0000-0000-0000-000000000003'
\set student_b '00000000-0000-0000-0000-000000000004'
\set outsider '00000000-0000-0000-0000-000000000005'
\set admin '00000000-0000-0000-0000-000000000006'
\set inactive '00000000-0000-0000-0000-000000000007'
\set course '10000000-0000-0000-0000-000000000001'
\set course2 '10000000-0000-0000-0000-000000000002'
\set legacy '10000000-0000-0000-0000-000000000003'
select (now() at time zone 'Asia/Kuala_Lumpur')::date as today \gset
select public.test_assert((select count(*)=2 from public.attendance_records),'legacy rows retained');
select set_config('request.jwt.claim.sub',:'teacher',false);
select public.get_teacher_attendance_report(:'legacy',date :'today'-1) as report \gset
select public.test_assert((:'report'::jsonb->>'roster_complete')::boolean=false,'legacy denominator unknown');
select public.test_assert(jsonb_array_length(:'report'::jsonb->'students')=1,'legacy duplicate counted once');
select public.test_assert(public.get_teacher_attendance_report(:'course',:'today')->>'has_occurrence'='false','unopened class is not absent');
select public.create_attendance_session_for_schedule(:'course')->>'code' as code \gset
select public.create_attendance_session_for_schedule(:'course2')->>'code' as code2 \gset
select public.test_assert((select count(*)=2 from public.attendance_sessions where ended_at is null and expires_at>now()),'opening another class keeps first code active');
select public.test_assert(public.get_teacher_attendance_report(:'course',:'today')->'students'->0->>'status'='pending','not checked in during class stays pending');

set role authenticated;
select set_config('request.jwt.claim.sub',:'other_teacher',false);
select public.test_assert(jsonb_array_length(public.list_teacher_attendance_courses())=0,'other teacher has no access to course list');
select public.test_error(format('select public.get_teacher_attendance_report(%L,%L)',:'course',:'today'),'not authorized');
select public.test_assert((select count(*)=0 from public.attendance_records),'RLS hides other teacher student IPs');
select public.test_error(format('select public.create_attendance_session_for_schedule(%L)',:'course'),'own class');
select set_config('request.jwt.claim.sub',:'student',false);
select public.test_error('select public.list_teacher_attendance_courses()','Staff access required');
select * from public.check_in_attendance(:'code','Fixture phone','192.168.0.10');
select public.test_assert((select count(*)=3 from public.attendance_records),'student sees only own records');
select public.test_assert(public.get_student_attendance_today_v2()->0->>'status'='attended','student status updated');
select public.test_error(format('select public.check_in_attendance(%L,%L,null)',:'code','Fixture'),'already recorded');
select public.test_error('select public.check_in_attendance(''https://example.test/123456'',''Fixture'',null)','not found');
select set_config('request.jwt.claim.sub',:'outsider',false);
select public.test_error(format('select public.check_in_attendance(%L,%L,null)',:'code','Fixture'),'not enrolled');
select set_config('request.jwt.claim.sub',:'inactive',false);
select public.test_error(format('select public.check_in_attendance(%L,%L,null)',:'code','Fixture'),'Student access required');
select public.test_error('select public.list_teacher_attendance_courses()','Staff access required');
select set_config('request.jwt.claim.sub','',false);
select public.test_error('select public.list_teacher_attendance_courses()','Staff access required');
select public.test_error('select public.get_student_attendance_today_v2()','Student access required');
reset role;

-- Edit the live enrollment after first opening. The daily roster stays frozen.
delete from public.class_enrollments where schedule_id=:'course' and student_id=:'student_b';
insert into public.class_enrollments values(:'course',:'outsider',:'teacher',now());
select set_config('request.jwt.claim.sub',:'teacher',false);
select public.get_teacher_attendance_report(:'course',:'today') as report \gset
select public.test_assert(jsonb_array_length(:'report'::jsonb->'students')=2,'roster size preserved after edit');
select public.test_assert(exists(select 1 from jsonb_array_elements(:'report'::jsonb->'students') s where s->>'student_id'=:'student_b'),'removed enrollee remains on snapshot');
select public.create_attendance_session_for_schedule(:'course')->>'code' as new_code \gset
select set_config('request.jwt.claim.sub',:'student',false);
select public.test_error(format('select public.check_in_attendance(%L,%L,null)',:'new_code','Fixture'),'already recorded');
select public.test_error(format('select public.check_in_attendance(%L,%L,null)',:'code','Fixture'),'not found');
select set_config('request.jwt.claim.sub',:'outsider',false);
select public.test_error(format('select public.check_in_attendance(%L,%L,null)',:'new_code','Fixture'),'not enrolled');

-- Frozen timetable protects attendance from later time edits.
update public.class_schedules set starts_at='23:58',ends_at='23:59' where id=:'course';
select set_config('request.jwt.claim.sub',:'student_b',false);
select * from public.check_in_attendance(:'new_code','Fixture tablet',null);
select public.test_assert(exists(select 1 from jsonb_array_elements(public.get_student_attendance_today_v2()) s
 where s->>'schedule_id'=:'course' and s->>'status'='attended'),'removed student retains own daily attendance');
-- Another occurrence: one attended / two eligible; close it to test absence.
select set_config('request.jwt.claim.sub',:'student',false);
select * from public.check_in_attendance(:'code2','Fixture phone','192.168.0.10');
update public.attendance_occurrences set ends_at=clock_timestamp()-interval '1 second' where schedule_id=:'course2';
select set_config('request.jwt.claim.sub',:'teacher',false);
select public.get_teacher_attendance_report(:'course2',:'today') as report \gset
select public.test_assert(:'report'::jsonb->>'closed'='true','server marks class closed');
select public.test_assert((select count(*)=1 from jsonb_array_elements(:'report'::jsonb->'students') s where s->>'status'='absent'),'only closed class has absent student');
select public.test_assert((select count(*)=1 from jsonb_array_elements(:'report'::jsonb->'students') s where s->>'status'='attended'),'correct closed denominator 1 of 2');
select public.test_assert(exists(select 1 from jsonb_array_elements(:'report'::jsonb->'students') s where s->>'reported_ip'='192.168.0.10'),'teacher sees reported IP');
select public.test_assert(not exists(select 1 from jsonb_array_elements(:'report'::jsonb->'students') s where s->>'status'='absent' and s->>'reported_ip' is not null),'no invented IP for absent');
select public.delete_class_schedule(:'course2');
select public.test_assert((select not is_active from public.class_schedules where id=:'course2'),'deleted class archived');
select public.test_assert(public.get_teacher_attendance_report(:'course2',:'today')->>'has_occurrence'='true','archived attendance retained');
select public.test_assert(jsonb_array_length(public.list_teacher_attendance_courses())=3,'archive remains reviewable');
set role authenticated;
select set_config('request.jwt.claim.sub',:'admin',false);
select public.test_error(format('select public.get_teacher_attendance_report(%L,%L)',:'course',:'today'),'not authorized');
select public.test_assert((select count(*)=0 from public.attendance_records),'unrelated Admin cannot read attendance IP records');
reset role;
-- No new privileged function is exposed to anonymous callers.
select public.test_assert(not has_function_privilege('anon','public.get_teacher_attendance_report(uuid,date)','EXECUTE'),'anonymous report RPC revoked');
select public.test_assert(not has_table_privilege('authenticated','public.attendance_occurrence_students','SELECT'),'no direct unrestricted snapshot reads');

-- Inactive staff must not bypass old schedule/enrollment endpoints.
select set_config('request.jwt.claim.sub',:'teacher',false);
update public.profiles set is_active=false where id=:'teacher';
select public.test_error('select public.list_active_students()','Staff access required');
select public.test_error(format('select public.get_schedule_student_ids(%L)',:'course'),'Staff access required');
select public.test_error(format('select public.update_class_schedule_with_students(%L,''Denied'',''TEST'',1::smallint,''09:00''::time,''10:00''::time,array[%L::uuid])',:'course',:'student'),'Staff access required');
select public.test_error(format('select public.create_attendance_session_for_schedule(%L)',:'course'),'Staff access required');
set role authenticated;
select public.test_assert((select count(*)=0 from public.attendance_records),'inactive teacher cannot read attendance records');
reset role;
update public.profiles set is_active=true where id=:'teacher';
select set_config('request.jwt.claim.sub',:'inactive',false);
select public.test_error('select * from public.get_attendance_today()','Student access required');

-- An early QR can be generated; check-in must wait for the frozen class start.
update public.attendance_occurrences set starts_at=clock_timestamp()+interval '1 minute',ends_at=clock_timestamp()+interval '2 minutes'
 where schedule_id=:'course';
select set_config('request.jwt.claim.sub',:'student',false);
select public.test_error(format('select public.check_in_attendance(%L,%L,null)',:'new_code','Fixture'),'scheduled class time');
update public.attendance_occurrences set starts_at=clock_timestamp()-interval '2 minutes',ends_at=clock_timestamp()-interval '1 minute'
 where schedule_id=:'course';
select public.test_error(format('select public.check_in_attendance(%L,%L,null)',:'new_code','Fixture'),'scheduled class time');
update public.attendance_sessions set starts_at=clock_timestamp()-interval '2 minutes',expires_at=clock_timestamp()-interval '1 second' where code=:'new_code';
select public.test_error(format('select public.check_in_attendance(%L,%L,null)',:'new_code','Fixture'),'expired');

select set_config('request.jwt.claim.sub',:'inactive',false);
select public.test_assert(not public.is_schedule_member(:'course'),'inactive membership helper returns false');
select public.test_error('select public.create_class_schedule(''Denied'',''TEST'',1::smallint,''09:00''::time,''10:00''::time)','Staff access required');

-- Changing the room label after opening must not rewrite student location.
update public.campus_rooms set name='Changed after opening' where id='TEST';
select set_config('request.jwt.claim.sub',:'student',false);
select public.test_assert(exists(select 1 from jsonb_array_elements(public.get_student_attendance_today_v2()) s
  where s->>'schedule_id'=:'course' and s->>'location'='Test block · Test room · Test room'),
  'student location uses frozen occurrence, not edited room label');
