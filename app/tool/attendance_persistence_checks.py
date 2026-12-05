"""030 integration checks against the isolated local PostgreSQL fixture only."""
import json
import time
from concurrent.futures import ThreadPoolExecutor


def checks(query):
    owner = '00000000-0000-0000-0000-000000000001'
    other = '00000000-0000-0000-0000-000000000002'
    student = '00000000-0000-0000-0000-000000000003'
    second = '00000000-0000-0000-0000-000000000004'
    admin = '00000000-0000-0000-0000-000000000006'
    course = '30000000-0000-0000-0000-000000000001'
    course2 = '30000000-0000-0000-0000-000000000002'
    checks_run = 0

    def check(ok, label):
        nonlocal checks_run
        assert ok, label
        checks_run += 1
        print('PASS 030:', label)

    def user(uid, sql):
        raw = query(f"set role authenticated; select set_config('request.jwt.claim.sub','{uid}',false); {sql}")
        return raw.strip().splitlines()[-1]

    def data(uid, sql):
        return json.loads(user(uid, sql))

    def denied(uid, sql, expected):
        try:
            user(uid, sql)
        except RuntimeError as error:
            check(expected in str(error), f'rejected {expected}')
        else:
            raise AssertionError('Unexpected permission/write success: ' + sql)

    today = query("select (clock_timestamp() at time zone 'Asia/Kuala_Lumpur')::date;").strip()
    query(f"""
    insert into public.class_schedules(id,title,room_id,weekday,starts_at,ends_at,created_by)
    values('{course}','Persistent fixture','TEST',extract(isodow from now() at time zone 'Asia/Kuala_Lumpur'),
      '00:00','23:59:59','{owner}'),
      ('{course2}','Admin persistent fixture','TEST',extract(isodow from now() at time zone 'Asia/Kuala_Lumpur'),
      '00:00','23:59:59','{admin}');
    insert into public.class_enrollments(schedule_id,student_id,enrolled_by)
    values('{course}','{student}','{owner}'),('{course}','{second}','{owner}'),
      ('{course2}','{student}','{admin}'),('{course2}','{second}','{admin}');
    """)
    create = f"select public.create_attendance_session_for_schedule('{course}');"
    with ThreadPoolExecutor(max_workers=2) as pool:
        sessions = list(pool.map(lambda _: data(owner, create), range(2)))
    saved = sessions[0]
    check(sessions[0]['id'] == sessions[1]['id'] and sessions[0]['code'] == sessions[1]['code'],
          'simultaneous generate calls return same persisted ID and code')
    check(len(saved['code']) == 6 and saved['code'].isdigit(), 'six digits incl. leading-zero compatibility')
    restored = data(owner, 'select public.get_active_attendance_sessions();')
    check(any(s['id'] == saved['id'] and s['code'] == saved['code'] for s in restored),
          'new connection restores exact code and QR payload')
    occurrence = saved['occurrence_id']
    check(query(f"select (expires_at=(select ends_at from public.attendance_occurrences where id='{occurrence}'))::text from public.attendance_sessions where id='{saved['id']}';").strip() == 'true',
          'code expires at frozen classroom end')
    another = data(admin, f"select public.create_attendance_session_for_schedule('{course2}');")
    check(another['code'] != saved['code'], 'different classrooms receive globally unique codes')
    check(all(s['id'] != saved['id'] for s in data(admin, 'select public.get_active_attendance_sessions();')),
          'other Admin cannot recover owner QR')
    denied(other, create, 'not authorized')
    denied(admin, f"select public.rotate_attendance_session('{course}');", 'not authorized')
    denied(student, 'select public.get_active_attendance_sessions();', 'Staff access required')
    denied(owner, f"select public.ensure_attendance_session('TEST','{course}',true);", 'permission denied')
    rotated = data(owner, f"select public.rotate_attendance_session('{course}');")
    check(rotated['code'] != saved['code'] and rotated['id'] != saved['id'], 'only explicit New code rotates')
    denied(student, f"select * from public.check_in_attendance('{saved['code']}','Fixture',null);", 'not found')
    check(data(owner, create)['code'] == rotated['code'], 'retry after rotation still returns active code')
    user(student, f"select row_to_json(r) from public.check_in_attendance('{rotated['code']}','Original phone','192.168.5.11') r;")
    record = query(f"select row_to_json(a) from public.attendance_records a where occurrence_id='{occurrence}' and student_id='{student}';").strip()

    def change(uid, who, status, note='Fixture correction'):
        return data(uid, f"select public.set_student_attendance_status('{course}','{today}','{who}','{status}','{note}');")

    def row(report, who):
        return next(s for s in report['students'] if s['student_id'] == who)

    changed = change(owner, student, 'absent')
    check(row(changed, student)['status'] == 'absent' and row(changed, student)['manual_status'] == 'absent',
          'owner can correct real scan to Absent')
    check(row(changed, student)['reported_ip'] == '192.168.5.11', 'manual change retains original IP')
    check(query(f"select row_to_json(a) from public.attendance_records a where occurrence_id='{occurrence}' and student_id='{student}';").strip() == record,
          'manual change never mutates physical attendance record')
    student_rows = data(student, 'select public.get_student_attendance_today_v2();')
    check(next(r for r in student_rows if r['schedule_id'] == course)['status'] == 'absent',
          'student sees same effective status as teacher')
    denied(student, f"select * from public.check_in_attendance('{rotated['code']}','Bypass',null);", 'set by your teacher')
    changed2 = change(owner, second, 'attended')
    check(row(changed2, second)['status'] == 'attended' and row(changed2, second)['checked_in_at'] is None
          and row(changed2, second)['reported_ip'] is None, 'manual present fabricates no scan time or IP')
    check(bool(row(changed2, second)['adjusted_at']) and row(changed2, second)['adjusted_by_name'] == 'Fixture 1',
          'manual source and timestamp visible to owner')
    denied(other, f"select public.set_student_attendance_status('{course}','{today}','{student}','attended','');", 'not authorized')
    denied(admin, f"select public.set_student_attendance_status('{course}','{today}','{student}','attended','');", 'not authorized')
    denied(student, f"select public.set_student_attendance_status('{course}','{today}','{student}','attended','');", 'Staff access required')
    denied(owner, f"select public.set_student_attendance_status('{course}','{today}','{other}','attended','');", 'roster')
    denied(owner, f"select public.set_student_attendance_status('{course}','{today}','{student}','invalid','');", 'valid attendance status')
    denied(owner, f"select public.set_student_attendance_status('{course}','{today}','{student}',null,'');", 'valid attendance status')
    denied(owner, f"select public.set_student_attendance_status('{course}','{today}','{student}','attended',repeat('x',501));", '500 characters')
    denied(owner, 'select * from public.attendance_adjustment_audit;', 'permission denied')
    denied(student, 'select * from public.attendance_adjustments;', 'permission denied')
    check(row(change(owner, student, 'automatic'), student)['status'] == 'attended', 'reset restores original successful scan')
    check(row(change(owner, second, 'automatic'), second)['status'] == 'pending', 'reset unscanned ongoing student becomes Pending')
    before = query(f"select count(*) from public.attendance_adjustment_audit where occurrence_id='{occurrence}';").strip()
    change(owner, second, 'automatic')
    after = query(f"select count(*) from public.attendance_adjustment_audit where occurrence_id='{occurrence}';").strip()
    check(before == after == '4', 'append-only audit records actual corrections; duplicate reset has no duplicate audit')
    user(owner, f"select public.end_attendance_session('{rotated['id']}');")
    check(all(s['id'] != rotated['id'] for s in data(owner, 'select public.get_active_attendance_sessions();')), 'ended session never restored')
    reopened = data(owner, create)
    check(reopened['code'] != rotated['code'], 'explicitly reopening closed session gets distinct globally unique code')
    # Check-in/correction concurrently cannot fabricate a duplicate; correction wins effective result.
    def scan():
        try:
            user(second, f"set application_name='attendance-030-scan'; select row_to_json(r) from public.check_in_attendance('{reopened['code']}','Lock barrier',null) r;")
            return 'scan'
        except RuntimeError as error:
            assert 'set by your teacher' in str(error), error
            return 'blocked'
    # Force the scan to hold the student lock BEFORE its FK insert check, while
    # correction locks the occurrence then waits for that student. An UPDATE
    # lock on occurrence used to deadlock; NO KEY UPDATE must allow the FK.
    query("""create function public.test_030_record_barrier() returns trigger language plpgsql as $$
      begin if new.device_name='Lock barrier' then perform pg_sleep(1); end if; return new; end $$;
      create trigger test_030_record_barrier before insert on public.attendance_records
      for each row execute function public.test_030_record_barrier();""")
    with ThreadPoolExecutor(max_workers=2) as pool:
        scan_task = pool.submit(scan)
        for _ in range(100):
            if query("select count(*) from pg_stat_activity where application_name='attendance-030-scan' and wait_event='PgSleep';").strip() == '1':
                break
            time.sleep(.02)
        else:
            raise AssertionError('030 scan barrier not reached')
        tasks = [scan_task, pool.submit(change, owner, second, 'absent')]
        [task.result() for task in tasks]
    query('drop trigger test_030_record_barrier on public.attendance_records; drop function public.test_030_record_barrier();')
    report = data(owner, f"select public.get_teacher_attendance_report('{course}','{today}');")
    check(row(report, second)['status'] == 'absent', 'concurrent scan and correction serialize to teacher decision')
    check(query(f"select count(*)<=1 from public.attendance_records where occurrence_id='{occurrence}' and student_id='{second}';").strip() == 't',
          'concurrent change cannot duplicate attendance')
    query(f"update public.attendance_occurrences set starts_at=clock_timestamp()-interval '2 hours',ends_at=clock_timestamp()-interval '1 hour' where id='{occurrence}';")
    report = data(owner, f"select public.get_teacher_attendance_report('{course}','{today}');")
    check(report['closed'] and len(report['students']) == 2 and sorted(s['status'] for s in report['students']) == ['absent','attended'],
          'closed report uses stable roster denominator and effective results')
    check(row(change(owner, second, 'attended'), second)['status'] == 'attended', 'historical class allows owner correction after end')
    check(all(s['schedule_id'] != course for s in data(owner, 'select public.get_active_attendance_sessions();')), 'class expiry hides otherwise unended QR')
    denied(owner, create, 'until class ends')
    query(f"update public.attendance_occurrences set cancelled_at=clock_timestamp() where id='{occurrence}';")
    denied(owner, f"select public.set_student_attendance_status('{course}','{today}','{student}','absent','');", 'Cancelled attendance')
    denied(owner, create, 'cancelled')
    # Admin has exactly the same editing capability on their OWN course.
    own_admin = data(admin, f"select public.set_student_attendance_status('{course2}','{today}','{student}','attended','Admin fixture');")
    check(row(own_admin, student)['status'] == 'attended', 'Admin owner may edit own students without global override')
    query(f"update public.attendance_occurrences set starts_at=clock_timestamp()+interval '10 minutes',ends_at=clock_timestamp()+interval '1 hour' where id='{another['occurrence_id']}';")
    denied(admin, f"select public.set_student_attendance_status('{course2}','{today}','{student}','absent','');", 'before class starts')
    print(f'PASS: {checks_run} new persistent-code/correction checks; no remote connection.')
