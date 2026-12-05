"""Isolated PostgreSQL checks for 031. Never connects to Supabase/production."""
from pathlib import Path
import tempfile
from concurrent.futures import ThreadPoolExecutor
import time
import re
from attendance_db_test import BIN, M, table, function, source, run


def main():
    scratch = Path(tempfile.mkdtemp(prefix='uniserve-read-state-pg-'))
    data = scratch / 'data'
    started = False
    checks = 0
    try:
        run([BIN/'initdb.exe', '-D', data, '-U', 'postgres', '-A', 'trust', '--encoding=UTF8', '--locale=C'])
        run([BIN/'pg_ctl.exe', '-D', data, '-l', scratch/'server.log', '-o', '-p 55436 -h 127.0.0.1', '-w', 'start'])
        started = True
        psql = [BIN/'psql.exe', '-X', '-h', '127.0.0.1', '-p', '55436', '-U', 'postgres', '-d', 'postgres', '-v', 'ON_ERROR_STOP=1']
        def sql(text):
            return run(psql + ['-Atq', '-c', text]).strip()
        def user(uid, text):
            return sql(f"set role authenticated; select set_config('request.jwt.claim.sub','{uid}',false); {text}").splitlines()[-1:]
        def check(condition, label):
            nonlocal checks
            assert condition, label
            checks += 1
            print('PASS:', label)
        def denied(uid, text):
            try:
                user(uid, text)
                return False
            except RuntimeError:
                return True
        uid = lambda n: f'00000000-0000-0000-0000-{n:012d}'
        setup = """
create role anon; create role authenticated;
create schema auth;
create table auth.users(id uuid primary key);
create function auth.uid() returns uuid language sql stable as
$$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
grant usage on schema public,auth to authenticated,anon;
create type public.campus_role as enum ('student','staff','admin');
"""
        setup += table('202611080001', 'profiles') + function('202611080001', 'current_campus_role')
        setup += table('202611080005', 'announcements') + table('202611080005', 'announcement_reads')
        setup += table('202611090009', 'community_messages') + table('202611090009', 'direct_conversations')
        setup += table('202611090010', 'in_app_notifications')
        setup += "alter table public.announcements add column updated_at timestamptz not null default now();"
        setup += "alter table public.direct_conversations add column status text default 'open';"
        setup += "alter table public.direct_conversations drop constraint direct_conversations_student_id_staff_id_key;"
        # Real owning unread query, not a test double.
        old = source('202611090007')
        a = old.index('create function public.get_unread_announcements()')
        b = old.index('create or replace function public.update_announcement', a)
        setup += old[a:b]
        setup += "grant execute on function public.get_unread_announcements() to authenticated;"
        setup += re.search(r'create table public.notification_push_queue \([\s\S]*?\n\);', source('202611150020')).group()
        sql(setup)
        for n, role in [(1,'student'),(2,'staff'),(3,'admin'),(4,'student'),(5,'staff')]:
            sql(f"insert into auth.users values('{uid(n)}'); insert into profiles(id,email,full_name,role) values('{uid(n)}','u{n}@test.local','User {n}','{role}');")
        # Pre-migration inconsistent legacy state: receipt without badge write,
        # badge write without receipt, and a resolved conversation notification.
        for n in (101,102):
            sql(f"insert into announcements(id,title,message,created_by) values('{uid(n)}','Notice','Body text','{uid(2)}');")
        sql(f"insert into announcement_reads values('{uid(101)}','{uid(1)}',now());")
        sql(f"insert into in_app_notifications(recipient_id,kind,title,body,entity_id,is_read) values('{uid(1)}','announcement','Notice','Body','{uid(101)}',false),('{uid(4)}','announcement','Notice','Body','{uid(102)}',true);")
        migration = next(M.glob('202612050031*.sql'))
        sql(migration.read_text(encoding='utf-8'))
        sql(migration.read_text(encoding='utf-8'))
        check(sql(f"select is_read from in_app_notifications where entity_id='{uid(101)}';") == 't', 'legacy receipt repairs badge, rerun safe')
        check(sql(f"select count(*) from announcement_reads where user_id='{uid(4)}' and announcement_id='{uid(102)}';") == '1', 'legacy badge repairs receipt')
        sql("create trigger announcement_notifications after insert or update or delete on announcements for each row execute function notify_announcement();")
        sql(f"insert into announcements(id,title,message,created_by) values('{uid(103)}','New notice','New content','{uid(2)}');")
        version = sql(f"select updated_at from announcements where id='{uid(103)}';")
        for n,role in [(1,'student'),(2,'staff'),(3,'admin')]:
            # Each role can acknowledge an announcement without affecting another reader.
            check(user(uid(n),f"select mark_announcement_version_read('{uid(103)}','{version}');") == ['t'], f'{role}: atomic announcement receipt succeeds')
            check(sql(f"select count(*) from announcement_reads where announcement_id='{uid(103)}' and user_id='{uid(n)}';") == '1', f'{role}: own receipt only')
            check(user(uid(n),f"select count(*) from get_unread_announcements() where id='{uid(103)}';") == ['0'], f'{role}: unread announcement query agrees')
        check(user(uid(4),f"select count(*) from get_my_notifications() where entity_id='{uid(103)}';") == ['1'], 'other student remains unread')
        sql(f"update announcements set expires_at=now()+interval '1 day' where id='{uid(103)}';")
        check(user(uid(1),f"select count(*) from get_my_notifications() where entity_id='{uid(103)}';") == ['0'], 'metadata-only update does not resurrect badge')
        user(uid(2), f"select (update_announcement('{uid(103)}','Correction','Updated content','urgent')).id;")
        check(user(uid(1),f"select mark_announcement_version_read('{uid(103)}','{version}');") == ['f'], 'old displayed version cannot acknowledge new correction')
        check(user(uid(1),f"select count(*) from get_my_notifications() where entity_id='{uid(103)}';") == ['1'], 'correction stays unread after stale modal')
        nid = sql(f"select id from in_app_notifications where recipient_id='{uid(1)}' and entity_id='{uid(103)}';")
        user(uid(4),f"select mark_notification_read('{nid}');")
        check(sql(f"select is_read from in_app_notifications where id='{nid}';") == 'f', 'forged notification ID cannot acknowledge another user')
        user(uid(1),f"select mark_notification_read('{nid}');")
        check(user(uid(1),f"select count(*) from get_unread_announcements() where id='{uid(103)}';") == ['0'], 'banner read and announcement receipt agree')
        sql(f"update announcements set expires_at=now()-interval '1 second',published_at=now()-interval '1 day' where id='{uid(103)}';")
        check(user(uid(4),f"select count(*) from get_my_notifications() where entity_id='{uid(103)}';") == ['0'], 'expired announcements do not leave red dots')
        sql(f"insert into community_messages(id,sender_id,sender_name,body) values('{uid(201)}','{uid(4)}','Other','Hello');")
        sql(f"update announcements set expires_at=now()+interval '1 day' where id='{uid(103)}';")
        # Read-trigger cancellation is part of the real push queue contract.
        sql(f"insert into notification_push_queue(notification_id,recipient_id) values('{nid}','{uid(1)}');")
        sql(f"update in_app_notifications set is_read=false where id='{nid}';")
        user(uid(1),f"select mark_notification_read('{nid}');")
        check(sql(f"select delivered_at is not null from notification_push_queue where notification_id='{nid}';") == 't', 'read notification cancels its pending push')
        # Include a real foreign recipient ID, rather than only a nonexistent ID.
        sql(f"insert into in_app_notifications(id,recipient_id,kind,title,body,entity_id) values('{uid(4201)}','{uid(4)}','community_message','Other','Unread','{uid(201)}');")
        for n in (1,2,3):
            for message in (201,202):
                sql(f"insert into in_app_notifications(id,recipient_id,kind,title,body,entity_id) values('{uid(n*1000+message)}','{uid(n)}','community_message','Community','Hello','{uid(201)}');")
            user(uid(n),f"select mark_visible_chat_notifications_read(array['{uid(n*1000+201)}','{uid(4201)}']::uuid[]);")
            check(sql(f"select is_read from in_app_notifications where id='{uid(n*1000+201)}';") == 't', f'role {n}: bounded loaded message acknowledged')
            check(sql(f"select is_read from in_app_notifications where id='{uid(n*1000+202)}';") == 'f', f'role {n}: concurrent/unloaded message remains unread')
        check(sql(f"select count(*) from in_app_notifications where is_read and recipient_id='{uid(4)}' and kind='community_message';") == '0', 'bounded array cannot write another recipient')
        for conversation, status in [(301,'open'),(302,'resolved')]:
            sql(f"insert into direct_conversations(id,student_id,staff_id,status) values('{uid(conversation)}','{uid(1)}','{uid(2)}','{status}');")
            sql(f"insert into in_app_notifications(recipient_id,kind,title,body,entity_id,conversation_id) values('{uid(2)}','direct_message','Student','Question','{uid(401)}','{uid(conversation)}');")
        check(user(uid(2),"select count(*) from get_my_notifications() where kind='direct_message';") == ['1'], 'resolved conversation excluded from shell badge')
        check(user(uid(2),f"select unread_count from list_chat_contacts() where id='{uid(1)}';") == ['1'], 'contact and shell counts use same open conversation filter')
        check(user(uid(3),"select count(*) from get_my_notifications() where kind='direct_message';") == ['0'], 'admin cannot see unrelated direct notifications')
        check(denied(uid(1),"select mark_chat_notifications_read('announcement',null);"), 'legacy chat RPC cannot bypass announcement receipt')
        check(denied(uid(2),"select mark_chat_notifications_read('direct_message',null);"), 'legacy direct RPC requires a specific conversation')
        sql(f"update profiles set is_active=false where id='{uid(5)}';")
        check(denied(uid(5),f"select mark_announcement_read('{uid(101)}');"), 'inactive account cannot acknowledge')
        check(user(uid(5),"select count(*) from get_my_notifications();") == ['0'], 'inactive account feed is empty')
        # Force edit lock to precede a read from the stale modal.
        sql(f"insert into announcements(id,title,message,created_by) values('{uid(104)}','Race notice','Race body','{uid(2)}');")
        version = sql(f"select updated_at from announcements where id='{uid(104)}';")
        # Actual concurrency tested using role-bound independent connections.
        def edit():
            return user(uid(2),f"begin; select update_announcement('{uid(104)}','Edited notice','Edited body','normal'); select pg_sleep(0.8); commit;")
        with ThreadPoolExecutor(max_workers=2) as pool:
            editing = pool.submit(edit)
            for _ in range(100):
                if sql("select count(*) from pg_stat_activity where query like '%Edited notice%' and wait_event='PgSleep';") == '1': break
                time.sleep(.01)
            else: raise AssertionError('edit lock barrier not reached')
            check(user(uid(1),f"select mark_announcement_version_read('{uid(104)}','{version}');") == ['f'], 'concurrent edit/read serializes and rejects stale version')
            editing.result()
        print(f'{checks} read-state database checks passed; migration applied twice.')
    finally:
        if started: run([BIN/'pg_ctl.exe','-D',data,'-m','immediate','-w','stop'])


if __name__ == '__main__':
    main()
