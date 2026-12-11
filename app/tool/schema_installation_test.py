"""Install every migration in an isolated PostgreSQL Supabase-schema fixture.

Requires PostgreSQL17 tools (UNISERVE_PG_BIN or PATH). Does not connect to Supabase.
Auth and Storage service behavior is not simulated; this verifies SQL installation
order and real database permissions/functions.
"""
from pathlib import Path
import argparse
import tempfile
from attendance_db_test import BIN, M, run


def main():
    parser=argparse.ArgumentParser();parser.add_argument('--install-file',type=Path);args=parser.parse_args()
    scratch=Path(tempfile.mkdtemp(prefix='uniserve-schema-pg-'));started=False;checks=0
    try:
        run([BIN/'initdb.exe','-D',scratch/'data','-U','postgres','-A','trust','--encoding=UTF8','--locale=C'])
        run([BIN/'pg_ctl.exe','-D',scratch/'data','-l',scratch/'server.log','-o','-p 55438 -h 127.0.0.1','-w','start']);started=True
        psql=[BIN/'psql.exe','-X','-h','127.0.0.1','-p','55438','-U','postgres','-d','postgres','-v','ON_ERROR_STOP=1']
        def sql(text):return run(psql+['-Atq','-c',text]).strip()
        sql("""
create role anon; create role authenticated; create role service_role bypassrls;
create schema auth; create schema storage;
create table auth.users(id uuid primary key,email text,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as
$$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create function auth.role() returns text language sql stable as
$$ select nullif(current_setting('request.jwt.claim.role',true),'') $$;
create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
create table storage.objects(id uuid primary key default gen_random_uuid(),bucket_id text,name text);
alter table storage.objects enable row level security;
create function storage.foldername(text) returns text[] language sql immutable as
$$ select (string_to_array($1,'/'))[1:array_length(string_to_array($1,'/'),1)-1] $$;
grant usage on schema public,auth,storage to anon,authenticated,service_role;
create publication supabase_realtime;
""")
        if args.install_file:
            run(psql+['-f',args.install_file.resolve()]);print('INSTALLED BUNDLE',args.install_file.name,flush=True)
        else:
            for migration in sorted(M.glob('*.sql')):
                run(psql+['-f',migration]);print('INSTALLED',migration.name,flush=True)
        latest=next(M.glob('*0033*.sql'));run(psql+['-f',latest])
        def uid(n):return f'00000000-0000-0000-0000-{n:012d}'
        def user(n,query,role='authenticated'):
            return sql(f"set role {role}; select set_config('request.jwt.claim.sub','{uid(n)}',false); {query}").splitlines()[-1:]
        def check(value,label):
            nonlocal checks
            assert value,label;checks+=1;print('PASS',label,flush=True)
        def denied(n,query,role='authenticated'):
            try:user(n,query,role)
            except RuntimeError:return True
            return False
        for n,role in [(1,'student'),(2,'student'),(3,'staff'),(4,'admin'),(5,'student')]:
            sql(f"insert into auth.users(id,email) values('{uid(n)}','u{n}@example.test'); update profiles set role='{role}',is_active={n!=5} where id='{uid(n)}';")
        sql(f"insert into maintenance_requests(id,student_id,location,description) values('{uid(101)}','{uid(1)}','Block A','Broken light');")
        user(1,f"select update_maintenance_request('{uid(101)}','Block B','Updated light');")
        check(sql(f"select location from maintenance_requests where id='{uid(101)}';")=='Block B','owner edit succeeds')
        for n in [2,3,4,5]:
            check(denied(n,f"select update_maintenance_request('{uid(101)}','Block C','Wrong edit');"),f'account{n} cannot edit another owner report')
            check(denied(n,f"select delete_maintenance_request('{uid(101)}');"),f'account{n} cannot delete another owner report')
        check(denied(1,f"select update_maintenance_request('{uid(101)}','A','No');"),'invalid input rejected')
        check(denied(1,f"select update_maintenance_request('{uid(101)}','Block A','Broken light','{uid(2)}/photo.jpg');"),'foreign photo rejected even with null original')
        check(denied(1,f"select update_maintenance_request_status('{uid(101)}','resolved');"),'student cannot act as facilities')
        check(denied(5,f"select update_maintenance_request_status('{uid(101)}','resolved');"),'inactive role cannot bypass staff guard')
        check(denied(1,f"select delete_maintenance_request('{uid(101)}');",'anon'),'anonymous deletion denied')
        for state in ['assigned','progress','resolved']:
            user(3,f"select update_maintenance_request_status('{uid(101)}','{state}');")
            check(denied(1,f"select delete_maintenance_request('{uid(101)}');"),state+' report cannot be deleted')
            check(denied(1,f"select update_maintenance_request('{uid(101)}','Block C','Updated light');"),state+' report cannot be edited')
        user(4,f"select update_maintenance_request_status('{uid(101)}','submitted');")
        user(1,f"select delete_maintenance_request('{uid(101)}');")
        check(sql(f"select count(*) from maintenance_requests where id='{uid(101)}';")=='0','submitted owner deletion succeeds')
        check(denied(1,f"delete from maintenance_requests where id='{uid(101)}';"),'direct table deletion denied')
        print(f'ALL MIGRATIONS INSTALLED; ALL {checks} MAINTENANCE CHECKS PASSED',flush=True)
    finally:
        if started:run([BIN/'pg_ctl.exe','-D',scratch/'data','-m','fast','-w','stop'])


if __name__=='__main__':main()
