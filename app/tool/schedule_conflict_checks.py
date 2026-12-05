"""Real SQL conflict probes, called inside attendance_db_test's local instance."""
from concurrent.futures import ThreadPoolExecutor
import threading

OWNER = '00000000-0000-0000-0000-000000000001'
OTHER = '00000000-0000-0000-0000-000000000002'
ADMIN = '00000000-0000-0000-0000-000000000006'
STUDENTS = "array['00000000-0000-0000-0000-000000000003'::uuid,'00000000-0000-0000-0000-000000000004'::uuid]"


def checks(query, fixed=False):
    day = int(query("select extract(isodow from now() at time zone 'Asia/Kuala_Lumpur')::integer % 7 + 1;").strip())
    def user(uid, command):
        return query(f"set role authenticated; select set_config('request.jwt.claim.sub','{uid}',false); {command}")
    def rpc(title, room, start='09:00', end='10:00', students=STUDENTS):
        return f"select (public.create_class_schedule_with_students('{title}','{room}',{day}::smallint,'{start}'::time,'{end}'::time,{students})).id;"
    def rejected(uid, command, message):
        try:
            user(uid, command)
        except RuntimeError as error:
            assert message in str(error), str(error)
            return
        raise AssertionError(f'Expected rejection: {message}')
    def result(uid, command):
        try:
            user(uid, command)
            return 'success'
        except RuntimeError as error:
            return str(error)
    def clean():
        query("delete from public.class_schedules where room_id like 'DEBUG-%';")
    query("insert into public.campus_rooms(id,block,code,name,capacity) values ('DEBUG-A','Debug','DEBUG-A','Fixture A',20),('DEBUG-B','Debug','DEBUG-B','Fixture B',20);")
    try:
        user(OWNER, rpc('Debug A course','DEBUG-A'))
        for uid in [OTHER, ADMIN]:
            rejected(uid, rpc('Debug duplicate','DEBUG-A'), 'already has a class')
        print('PASS: sequential same day/room/time + same two students rejected for Staff and Admin')
        assert user(OTHER, "select count(*) from public.list_visible_class_schedules();").splitlines()[-1] == '0'
        print('PASS: hidden other-teacher course still blocks room booking without revealing its details')
        if fixed:
            rejected(OTHER, rpc('Debug overlapping students','DEBUG-B'), 'Students already have a class')
            print('PASS: same two students cannot overlap even in another room')
            for start, end in [('09:30','10:30'),('08:30','09:30'),('08:00','11:00'),('09:15','09:45')]:
                rejected(OTHER, rpc('Debug partial room','DEBUG-A',start,end), 'already has a class')
            print('PASS: partial overlaps and containment rejected')
            user(OTHER, rpc('Debug adjacent','DEBUG-A','10:00','11:00'))
            print('PASS: adjacent classes with no overlap allowed for same room and students')
            clean()
        else:
            user(OTHER, rpc('Debug overlapping students','DEBUG-B'))
            print('REPRODUCED BUG: same students accepted at the same time in another room')
            clean()

        # Delay the actual insert after existing application checks, making both
        # concurrent callers reach the write phase. This does not replace logic.
        query("""
create or replace function public.debug_delay_course_insert() returns trigger language plpgsql as $$
begin if new.title like 'Debug concurrent%' then perform pg_sleep(0.5); end if; return new; end $$;
create trigger debug_course_insert before insert on public.class_schedules
for each row execute function public.debug_delay_course_insert();
""")
        def race(room_b, first=OWNER, second=OTHER):
            barrier = threading.Barrier(2)
            def submit(args):
                uid, room = args
                barrier.wait(timeout=5)
                return result(uid, rpc('Debug concurrent '+uid[-1],room))
            with ThreadPoolExecutor(max_workers=2) as pool:
                return list(pool.map(submit,[(first,'DEBUG-A'),(second,room_b)]))
        outcomes = race('DEBUG-A')
        expected = 1 if fixed else 2
        assert outcomes.count('success') == expected, outcomes
        if fixed:
            assert any('already has a class' in x for x in outcomes), outcomes
            print('PASS: simultaneous same day/room/time requests permit exactly one course')
        else:
            print('REPRODUCED BUG: simultaneous same day/room/time requests both succeeded')
        clean()
        if fixed:
            outcomes = race('DEBUG-B')
            assert outcomes.count('success') == 1 and any('Students already have a class' in x for x in outcomes),outcomes
            print('PASS: simultaneous different-room/same-student requests permit exactly one course')
            clean()
            for first,second in [(OWNER,ADMIN),(ADMIN,OTHER)]:
                outcomes = race('DEBUG-A',first,second)
                assert outcomes.count('success') == 1 and any('already has a class' in x for x in outcomes),outcomes
                clean()
                outcomes = race('DEBUG-B',first,second)
                assert outcomes.count('success') == 1 and any('Students already have a class' in x for x in outcomes),outcomes
                clean()
            print('PASS: Staff-to-Admin and Admin-to-Staff concurrent conflicts are also rejected')
            user(OWNER,rpc('Debug single overlap','DEBUG-A'))
            one_student = "array['00000000-0000-0000-0000-000000000003'::uuid]"
            rejected(ADMIN,rpc('Debug one student','DEBUG-B',students=one_student),'Students already have a class')
            clean()
            print('PASS: one shared student is sufficient to reject overlapping classes')
            user(OWNER,rpc('Debug distinct students','DEBUG-A'))
            different_student = "array['00000000-0000-0000-0000-000000000005'::uuid]"
            user(OTHER,rpc('Debug independent','DEBUG-B',students=different_student))
            clean()
            print('PASS: different rooms with different students can share a time slot')

            for uid in [OTHER,ADMIN]:
                # Each role edits its own course; privacy is not bypassed.
                user(OWNER,rpc('Debug existing','DEBUG-A'))
                new_id = user(uid,rpc('Debug edit target','DEBUG-B','11:00','12:00')).splitlines()[-1]
                edit = f"select public.update_class_schedule_with_students('{new_id}','Debug edited','DEBUG-B',{day}::smallint,'09:00'::time,'10:00'::time,{STUDENTS});"
                rejected(uid,edit,'Students already have a class')
                edit = edit.replace("'DEBUG-B'","'DEBUG-A'")
                rejected(uid,edit,'already has a class')
                clean()
            print('PASS: editing an existing Staff/Admin course cannot bypass room/student conflicts')
            user(OWNER,rpc('Debug archive','DEBUG-A'))
            course_id=query("select id from public.class_schedules where title='Debug archive';").strip()
            user(OWNER,f"select public.delete_class_schedule('{course_id}');")
            user(OTHER,rpc('Debug reused','DEBUG-A'))
            print('PASS: archived course releases future weekly slot and student availability')
            clean()
        query('drop trigger debug_course_insert on public.class_schedules; drop function public.debug_delay_course_insert();')
    finally:
        clean()
        query("delete from public.campus_rooms where id like 'DEBUG-%';")
