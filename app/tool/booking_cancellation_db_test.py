"""Real local PostgreSQL checks for032. Never connects to production."""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import json
import os
import subprocess
import tempfile
import time

from attendance_db_test import BIN, M, table, function, run


def main():
    scratch = Path(tempfile.mkdtemp(prefix='uniserve-booking-pg-'))
    started = False
    checks = 0
    try:
        run([BIN/'initdb.exe', '-D', scratch/'data', '-U', 'postgres', '-A', 'trust', '--encoding=UTF8', '--locale=C'])
        run([BIN/'pg_ctl.exe', '-D', scratch/'data', '-l', scratch/'server.log', '-o', '-p 55437 -h 127.0.0.1', '-w', 'start'])
        started = True
        psql = [BIN/'psql.exe', '-X', '-h', '127.0.0.1', '-p', '55437', '-U', 'postgres', '-d', 'postgres', '-v', 'ON_ERROR_STOP=1']
        def sql(text): return run(psql + ['-Atq', '-c', text]).strip()
        def uid(n): return f'00000000-0000-0000-0000-{n:012d}'
        def as_user(n, text, role='authenticated'):
            return f"set role {role}; select set_config('request.jwt.claim.sub','{uid(n) if n else ''}',false); select set_config('request.jwt.claim.role','{role}',false); {text}"
        def user(n, text, role='authenticated'): return sql(as_user(n,text,role)).splitlines()[-1:]
        def check(condition, label):
            nonlocal checks
            assert condition, label
            checks += 1
            print('PASS:', label, flush=True)
        def denied(n, text, contains=None, role='authenticated'):
            try: user(n,text,role)
            except RuntimeError as error: return contains is None or contains in str(error)
            return False
        setup = """
create role anon; create role authenticated; create role service_role;
create schema auth; create table auth.users(id uuid primary key);
create function auth.uid() returns uuid language sql stable as
$$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create function auth.role() returns text language sql stable as
$$ select nullif(current_setting('request.jwt.claim.role',true),'') $$;
grant usage on schema public,auth to authenticated,anon,service_role;
create type public.campus_role as enum('student','staff','admin');
create type public.booking_status as enum('confirmed','cancelled');
"""
        setup += table('202611080001','profiles') + function('202611080001','current_campus_role')
        setup += table('202611080002','campus_rooms') + table('202611080002','room_bookings')
        setup += table('202611090010','in_app_notifications')
        setup += function('202611080002','create_room_booking')
        setup += """
alter table room_bookings enable row level security;
revoke all on room_bookings from anon,authenticated;
grant select on room_bookings to authenticated;
create policy room_bookings_own_or_staff_select on room_bookings for select to authenticated
using(user_id=auth.uid() or public.current_campus_role() in ('staff','admin'));
"""
        sql(setup)
        for prefix in ['202611080004','202611080006','202611150020']:
            sql(next(M.glob(prefix+'*.sql')).read_text(encoding='utf-8'))
        for n, role in [(1,'student'),(2,'student'),(3,'staff'),(4,'admin'),(5,'student')]:
            sql(f"insert into auth.users values('{uid(n)}'); insert into profiles(id,email,full_name,role,is_active) values('{uid(n)}','u{n}@example.test','Fixture {n}','{role}',{n != 5});")
        sql("insert into campus_rooms(id,block,code,name,capacity) values('A001','Block A','A001','Seminar',24),('A002','Block A','A002','Study',8);")
        original = sql("select md5(string_agg(pg_get_functiondef(oid),'|' order by oid)) from pg_proc where pronamespace='public'::regnamespace and proname in ('create_room_booking','create_room_booking_local','get_room_availability_local','get_room_booking_windows_local');")
        migration = next(M.glob('202612080032*.sql')).read_text(encoding='utf-8')
        sql(migration); sql(migration)
        check(original == sql("select md5(string_agg(pg_get_functiondef(oid),'|' order by oid)) from pg_proc where pronamespace='public'::regnamespace and proname in ('create_room_booking','create_room_booking_local','get_room_availability_local','get_room_booking_windows_local');"), 'migration reruns safely without changing create/availability functions')
        def seed(n, owner=1, start="now()+interval '10 minutes'", status='confirmed', room='A001'):
            sql(f"insert into room_bookings(id,room_id,user_id,starts_at,ends_at,status) values('{uid(n)}','{room}','{uid(owner)}',{start},({start})+interval '1 hour','{status}');")
        seed(101); seed(102,2); seed(103,start="now()-interval '10 minutes'"); seed(104,start="now()-interval '2 hours'");seed(105,status='cancelled')
        history=json.loads(user(1,'select get_my_room_booking_history();')[0])
        check({r['id'] for r in history}=={uid(n) for n in [101,103,104,105]},'history returns own rows only')
        check([r['id'] for r in history if r['can_cancel']]==[uid(101)],'eligibility comes from server time and confirmed state')
        check(denied(2,f"select cancel_room_booking('{uid(101)}');",'not owned'),'another student cannot cancel')
        check(denied(3,f"select cancel_room_booking('{uid(101)}');",'not owned'),'Staff has no cancellation override')
        check(denied(4,f"select cancel_room_booking('{uid(101)}');",'not owned'),'Admin has no cancellation override')
        check(denied(5,f"select cancel_room_booking('{uid(101)}');",'Active campus'),'inactive account denied')
        check(denied(0,f"select cancel_room_booking('{uid(101)}');",role='anon'),'anonymous execute denied')
        check(denied(1,f"update room_bookings set status='cancelled' where id='{uid(101)}';",'permission denied'),'direct table UPDATE still denied')
        check(denied(1,f"delete from room_bookings where id='{uid(101)}';",'permission denied'),'history DELETE still denied')
        for n in [103,104]:check(denied(1,f"select cancel_room_booking('{uid(n)}');",'not started'),f'started/ended booking{n} cannot be cancelled')
        check(denied(1,f"select cancel_room_booking('{uid(999)}');",'not owned'),'missing and foreign IDs share non-disclosing error')
        check(denied(1,'select get_my_room_booking_history();',role='anon'),'anonymous history denied')
        check(denied(5,'select get_my_room_booking_history();','Active campus'),'inactive history denied')
        user(1,f"select cancel_room_booking('{uid(101)}');")
        user(1,f"select cancel_room_booking('{uid(101)}');")
        check(sql(f"select status from room_bookings where id='{uid(101)}';")=='cancelled','owner cancellation is idempotent and retains row')
        for owner in [3,4]:
            seed(110+owner,owner=owner);user(owner,f"select cancel_room_booking('{uid(110+owner)}');")
            check(sql(f"select status from room_bookings where id='{uid(110+owner)}';")=='cancelled',f'role{owner} may cancel own booking')
        # Real queued reminders and unrelated notification records.
        sql("insert into in_app_notifications(recipient_id,kind,title,body,entity_id) values('"+uid(1)+"','announcement','Keep','Unread','"+uid(990)+"');")
        user(0,'select enqueue_due_booking_reminders();',role='service_role')
        check(sql(f"select count(*) from in_app_notifications where entity_id='{uid(102)}';")=='1','cron creates eligible reminder')
        user(2,f"select cancel_room_booking('{uid(102)}');")
        check(sql(f"select count(*) from in_app_notifications where entity_id='{uid(102)}';")=='0','cancellation removes reminder')
        check(sql('select count(*) from notification_push_queue q left join in_app_notifications n on n.id=q.notification_id where n.id is null;')=='0','reminder queue cascades without orphan')
        user(0,'select enqueue_due_booking_reminders();',role='service_role')
        check(sql(f"select count(*) from in_app_notifications where entity_id='{uid(102)}';")=='0','cron never recreates cancelled reminder')
        check(sql("select count(*) from in_app_notifications where kind='announcement' and not is_read;")=='1','other notification/read state untouched')
        # Availability and same-slot rebooking use unchanged real functions.
        date=sql("select (now() at time zone 'Asia/Kuala_Lumpur')::date+1;")
        created=user(1,f"select (create_room_booking_local('A002','{date}','09:00','10:00')).id;")[0]
        check(user(2,f"select is_booked from get_room_availability_local('{date}','09:00','10:00') where room_id='A002';")==['t'],'confirmed booking blocks availability')
        user(1,f"select cancel_room_booking('{created}');")
        check(user(2,f"select is_booked from get_room_availability_local('{date}','09:00','10:00') where room_id='A002';")==['f'],'cancelled slot becomes available')
        check(user(2,f"select count(*) from get_room_booking_windows_local('{date}') where room_id='A002';")==['0'],'cancelled interval disappears from day windows')
        # Deterministic barriers: observe pg_sleep while transaction owns its locks.
        def background(text, app):
            output=(scratch/(app+'.log')).open('wb')
            process=subprocess.Popen([str(x) for x in psql+['-c',f"set application_name='{app}';"+text]],stdout=output,stderr=subprocess.STDOUT,creationflags=subprocess.CREATE_NO_WINDOW if os.name=='nt' else 0)
            for _ in range(250):
                if sql(f"select count(*) from pg_stat_activity where application_name='{app}' and wait_event='PgSleep';")=='1':return process,output
                if process.poll() is not None:raise AssertionError((scratch/(app+'.log')).read_text())
                time.sleep(.01)
            raise AssertionError('barrier not reached')
        def finish(pair):
            process,output=pair
            try:check(process.wait(timeout=10)==0,'concurrent transaction commits')
            finally:output.close()
        user(1,f"select (create_room_booking_local('A002','{date}','09:00','10:00')).id;")
        current=sql("select id from room_bookings where room_id='A002' and status='confirmed';")
        pair=background(as_user(1,f"begin;select cancel_room_booking('{current}');select pg_sleep(1);commit;"),'cancel-rebook')
        result=user(2,f"select (create_room_booking_local('A002','{date}','09:00','10:00')).status;")
        finish(pair);check(result==['confirmed'],'waiting same-slot creation succeeds after cancellation commit')
        seed(201)
        with ThreadPoolExecutor(max_workers=2) as pool:
            results=list(pool.map(lambda _:user(1,f"select cancel_room_booking('{uid(201)}');"),range(2)))
        check(len(results)==2 and sql(f"select status from room_bookings where id='{uid(201)}';")=='cancelled','two simultaneous cancels safely converge')
        seed(202)
        pair=background(as_user(1,f"begin;select cancel_room_booking('{uid(202)}');select pg_sleep(1);commit;"),'cancel-cron')
        user(0,'select enqueue_due_booking_reminders();',role='service_role');finish(pair)
        user(0,'select enqueue_due_booking_reminders();',role='service_role')
        check(sql(f"select count(*) from in_app_notifications where entity_id='{uid(202)}';")=='0','cron racing cancellation leaves no reminder')
        seed(203)
        pair=background(as_user(0,"begin;select enqueue_due_booking_reminders();select pg_sleep(1);commit;",'service_role'),'cron-cancel')
        user(1,f"select cancel_room_booking('{uid(203)}');");finish(pair)
        check(sql(f"select count(*) from in_app_notifications where entity_id='{uid(203)}';")=='0','cancellation racing committed cron removes reminder')
        pair=background("begin;select pg_advisory_xact_lock(hashtextextended('A001',0));select pg_sleep(2);commit;",'after-start')
        seed(204,start="clock_timestamp()+interval '0.5 seconds'")
        check(denied(1,f"select cancel_room_booking('{uid(204)}');",'not started'),'time rechecked after waiting; old transaction cannot bypass start')
        finish(pair)
        check(sql(f"select status from room_bookings where id='{uid(204)}';")=='confirmed','boundary rejection preserves original booking')
        print(f'ALL {checks} CHECKS PASSED; temporary local cluster: {scratch}',flush=True)
    finally:
        if started:run([BIN/'pg_ctl.exe','-D',scratch/'data','-m','fast','-w','stop'])


if __name__ == '__main__':main()
