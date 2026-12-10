"""Isolated PostgreSQL integration checks. Never connects to a remote database.

Requires local PostgreSQL 17 binaries. Extracts owning table/function definitions
from existing migrations, applies 025–030, and executes SQL assertions as real roles.
"""
import os
from pathlib import Path
import re
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor
import time
import shutil

ROOT = Path(__file__).resolve().parents[1]
_psql = shutil.which('psql')
BIN = Path(os.environ.get('UNISERVE_PG_BIN') or (
    str(Path(_psql).parent) if _psql else
    str(Path(os.environ.get('ProgramFiles', 'C:/Program Files')) / 'PostgreSQL/17/bin')))
M = ROOT / 'supabase/migrations'


def source(prefix):
    return next(M.glob(prefix + '*.sql')).read_text(encoding='utf-8')


def table(prefix, name):
    return re.search(r'create table if not exists public\.' + name + r' \([\s\S]*?\n\);', source(prefix)).group()


def function(prefix, name):
    return re.search(r'create or replace function public\.' + name + r'\([\s\S]*?\n\$\$;', source(prefix)).group()


def run(args):
    # Windows postgres may inherit pipe handles from pg_ctl. A real file avoids
    # communicate() waiting for EOF until the long-lived server exits.
    with tempfile.TemporaryFile() as output:
        result = subprocess.run([str(x) for x in args], stdout=output, stderr=subprocess.STDOUT,
                                timeout=90,
                                creationflags=subprocess.CREATE_NO_WINDOW if os.name == 'nt' else 0)
        output.seek(0)
        text = output.read().decode('utf-8', errors='replace')
    if result.returncode:
        raise RuntimeError(text)
    return text


def concurrency_checks(psql, scratch):
    teacher = '00000000-0000-0000-0000-000000000001'
    student = '00000000-0000-0000-0000-000000000003'
    other_student = '00000000-0000-0000-0000-000000000004'
    course = '10000000-0000-0000-0000-000000000003'
    def query(sql):
        return run(psql + ['-Atq', '-c', sql])
    def as_user(uid, sql):
        return f"set role authenticated; select set_config('request.jwt.claim.sub','{uid}',false); {sql}"
    code = query(as_user(teacher, f"select public.create_attendance_session_for_schedule('{course}')->>'code';")).splitlines()[-1]
    def check(uid):
        try:
            query(as_user(uid, f"select * from public.check_in_attendance('{code}','Concurrent fixture',null);"))
            return 'success'
        except RuntimeError as error:
            return str(error)
    with ThreadPoolExecutor(max_workers=2) as executor:
        results = list(executor.map(check, [student, student]))
    assert results.count('success') == 1 and any('already recorded' in r for r in results), results
    print('PASS: concurrent duplicate requests produce exactly one attendance')
    # Hold the session lock while ending it, then make check-in wait behind it.
    sql = as_user(teacher, f"begin; select public.end_attendance_session((select id from public.attendance_sessions where code='{code}')); select pg_sleep(1); commit;")
    with (scratch / 'close-race.log').open('wb') as output:
        process = subprocess.Popen([str(x) for x in psql + ['-c', "set application_name='uniserve-close-race';" + sql]],
                                   stdout=output, stderr=subprocess.STDOUT,
                                   creationflags=subprocess.CREATE_NO_WINDOW if os.name == 'nt' else 0)
        try:
            for _ in range(60):
                if query("select count(*) from pg_stat_activity where application_name='uniserve-close-race' and wait_event='PgSleep';").strip() == '1':
                    break
                time.sleep(.02)
            else:
                raise AssertionError('close/check-in race never reached locked barrier')
            result = check(other_student)
            assert 'not found' in result, result
            assert process.wait(timeout=10) == 0
        finally:
            if process.poll() is None:
                process.terminate()
    print('PASS: check-in waiting behind End session cannot write after closure')
    query(as_user(teacher, f"select public.delete_class_schedule('{course}');"))
    result = query(as_user(teacher, f"select public.get_teacher_attendance_report('{course}',(now() at time zone 'Asia/Kuala_Lumpur')::date);"))
    import json
    report = json.loads(result.splitlines()[-1])
    assert report['cancelled'] and any(row['status'] == 'cancelled' for row in report['students'])
    assert not any(row['status'] == 'absent' for row in report['students'])
    print('PASS: archiving before class ends cancels pending attendance without false absences')


def main():
    # Kept in the OS temporary directory for inspection; no recursive deletion.
    scratch = Path(tempfile.mkdtemp(prefix='uniserve-attendance-pg-')).resolve()
    data = scratch / 'data'
    port = '55435'
    started = False
    try:
        run([BIN / 'initdb.exe', '-D', data, '-U', 'postgres', '-A', 'trust', '--encoding=UTF8', '--locale=C'])
        run([BIN / 'pg_ctl.exe', '-D', data, '-l', scratch / 'server.log', '-o',
             f'-p {port} -h 127.0.0.1', '-w', 'start'])
        started = True
        psql = [BIN / 'psql.exe', '-X', '-h', '127.0.0.1', '-p', port, '-U', 'postgres', '-d', 'postgres', '-v', 'ON_ERROR_STOP=1']
        setup = """
create role anon;
create role authenticated;
create schema auth;
create table auth.users(id uuid primary key);
create function auth.uid() returns uuid language sql stable as
$$ select nullif(current_setting('request.jwt.claim.sub', true),'')::uuid $$;
grant usage on schema public, auth to authenticated, anon;
grant execute on function auth.uid() to authenticated, anon;
create type public.campus_role as enum ('student','staff','admin');
"""
        setup += table('202611080001', 'profiles') + '\n' + function('202611080001', 'current_campus_role')
        for prefix, name in [('202611080002', 'campus_rooms'), ('202611080003', 'class_schedules'),
                             ('202611090008', 'class_enrollments'), ('202611080002', 'attendance_sessions'),
                             ('202611080002', 'attendance_records')]:
            setup += '\n' + table(prefix, name)
        setup += """
alter table public.attendance_sessions add column room_id text references public.campus_rooms(id),
  add column schedule_id uuid references public.class_schedules(id) on delete set null;
alter table public.class_schedules enable row level security;
create policy class_schedules_enrolled_or_staff_select on public.class_schedules for select to authenticated using (
  public.current_campus_role() in ('staff','admin') or created_by=auth.uid());
alter table public.attendance_sessions enable row level security;
alter table public.attendance_records enable row level security;
grant select on public.attendance_sessions,public.attendance_records,public.class_schedules,public.class_enrollments to authenticated;
"""
        setup += function('202611090009', 'create_attendance_session')
        setup += function('202611090009', 'check_in_attendance')
        setup += function('202611080002', 'end_attendance_session')
        setup += function('202611090011', 'create_attendance_session_for_schedule')
        setup += """
revoke all on function public.create_attendance_session(text,uuid) from public;
revoke all on function public.check_in_attendance(text,text,inet) from public;
revoke all on function public.end_attendance_session(uuid) from public;
grant execute on function public.create_attendance_session(text,uuid),public.check_in_attendance(text,text,inet),
  public.end_attendance_session(uuid),public.create_attendance_session_for_schedule(uuid) to authenticated;
"""
        setup += (ROOT / 'test/database/attendance_fixture.sql').read_text(encoding='utf-8')
        (scratch / 'setup.sql').write_bytes(setup.encode('utf-8'))
        run(psql + ['-f', scratch / 'setup.sql'])
        run(psql + ['-f', M / '202612050025_teacher_attendance_audit.sql'])
        run(psql + ['-f', M / '202612050026_attendance_snapshot_location.sql'])
        run(psql + ['-f', M / '202612050027_shared_staff_schedules.sql'])
        # Re-running the visibility migration must remain safe.
        run(psql + ['-f', M / '202612050027_shared_staff_schedules.sql'])
        run(psql + ['-f', M / '202612050028_private_course_visibility.sql'])
        run(psql + ['-f', M / '202612050028_private_course_visibility.sql'])
        from schedule_conflict_checks import checks as schedule_checks
        def query(sql):
            return run(psql + ['-Atq','-c',sql])
        schedule_checks(query, fixed=False)
        run(psql + ['-f', M / '202612050029_schedule_conflict_guards.sql'])
        run(psql + ['-f', M / '202612050029_schedule_conflict_guards.sql'])
        schedule_checks(query, fixed=True)
        visibility = run(psql + ['-f', ROOT / 'test/database/private_schedule_assertions.sql'])
        print('\n'.join(line.split('NOTICE:  ')[-1] for line in visibility.splitlines() if 'PASS' in line))
        (scratch / 'visibility.log').write_bytes(visibility.encode('utf-8'))
        output = run(psql + ['-f', ROOT / 'test/database/attendance_assertions.sql'])
        print('\n'.join(line.split('NOTICE:  ')[-1] for line in output.splitlines() if 'PASS' in line))
        (scratch / 'assertions.log').write_bytes(output.encode('utf-8'))
        concurrency_checks(psql, scratch)
        run(psql + ['-f', M / '202612050030_persistent_attendance_and_corrections.sql'])
        run(psql + ['-f', M / '202612050030_persistent_attendance_and_corrections.sql'])
        from attendance_persistence_checks import checks as persistence_checks
        persistence_checks(query)
        print('PASS: local PostgreSQL migration and attendance assertions; no remote connection.')
    finally:
        if started:
            run([BIN / 'pg_ctl.exe', '-D', data, '-m', 'fast', '-w', 'stop'])
        print(f'Local test logs: {scratch}')


if __name__ == '__main__':
    main()
