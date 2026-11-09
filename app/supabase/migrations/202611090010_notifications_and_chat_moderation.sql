begin;

create table if not exists public.in_app_notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (
    kind in ('announcement', 'community_message', 'direct_message')
  ),
  title text not null,
  body text not null,
  entity_id uuid not null,
  conversation_id uuid,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists in_app_notifications_recipient_idx
on public.in_app_notifications (recipient_id, is_read, created_at desc);

create or replace function public.notify_community_message()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    insert into public.in_app_notifications (
      recipient_id, kind, title, body, entity_id
    )
    select profile.id, 'community_message', 'Student community',
      new.sender_name || ': ' || left(new.body, 180), new.id
    from public.profiles as profile
    where profile.is_active
      and profile.role in ('student', 'admin')
      and profile.id <> new.sender_id;
    return new;
  elsif tg_op = 'UPDATE' then
    update public.in_app_notifications
    set body = new.sender_name || ': ' || left(new.body, 180)
    where kind = 'community_message' and entity_id = new.id;
    return new;
  end if;
  delete from public.in_app_notifications
  where kind = 'community_message' and entity_id = old.id;
  return old;
end;
$$;

create or replace function public.notify_direct_message()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  recipient uuid;
begin
  if tg_op = 'INSERT' then
    select case
      when conversation.student_id = new.sender_id then conversation.staff_id
      else conversation.student_id
    end into recipient
    from public.direct_conversations as conversation
    where conversation.id = new.conversation_id;
    insert into public.in_app_notifications (
      recipient_id, kind, title, body, entity_id, conversation_id
    ) values (
      recipient, 'direct_message', new.sender_name,
      left(new.body, 180), new.id, new.conversation_id
    );
    return new;
  elsif tg_op = 'UPDATE' then
    update public.in_app_notifications set body = left(new.body, 180)
    where kind = 'direct_message' and entity_id = new.id;
    return new;
  end if;
  delete from public.in_app_notifications
  where kind = 'direct_message' and entity_id = old.id;
  return old;
end;
$$;

create or replace function public.notify_announcement()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    insert into public.in_app_notifications (
      recipient_id, kind, title, body, entity_id
    )
    select profile.id, 'announcement', new.title, left(new.message, 180), new.id
    from public.profiles as profile
    where profile.is_active and profile.role = 'student';
    return new;
  elsif tg_op = 'UPDATE' then
    update public.in_app_notifications
    set title = new.title, body = left(new.message, 180), is_read = false
    where kind = 'announcement' and entity_id = new.id;
    return new;
  end if;
  delete from public.in_app_notifications
  where kind = 'announcement' and entity_id = old.id;
  return old;
end;
$$;

drop trigger if exists community_message_notifications on public.community_messages;
create trigger community_message_notifications
after insert or update or delete on public.community_messages
for each row execute function public.notify_community_message();

drop trigger if exists direct_message_notifications on public.direct_messages;
create trigger direct_message_notifications
after insert or update or delete on public.direct_messages
for each row execute function public.notify_direct_message();

drop trigger if exists announcement_notifications on public.announcements;
create trigger announcement_notifications
after insert or update or delete on public.announcements
for each row execute function public.notify_announcement();

create or replace function public.mark_chat_notifications_read(
  notification_kind text,
  target_conversation_id uuid default null
)
returns void language sql security definer set search_path = '' as $$
  update public.in_app_notifications
  set is_read = true
  where recipient_id = (select auth.uid())
    and kind = notification_kind
    and (
      target_conversation_id is null or
      conversation_id = target_conversation_id
    );
$$;

-- Administrators can correct or remove community content as moderators.
create or replace function public.update_community_message(
  target_message_id uuid,
  message_body text
)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.community_messages set body = trim(message_body)
  where id = target_message_id
    and (
      sender_id = (select auth.uid()) or
      public.current_campus_role() = 'admin'
    );
  if not found then raise exception 'Message not found or not authorized'; end if;
end;
$$;

alter table public.in_app_notifications enable row level security;
revoke all on table public.in_app_notifications from anon, authenticated;
grant select on table public.in_app_notifications to authenticated;

drop policy if exists in_app_notifications_own_select
on public.in_app_notifications;
create policy in_app_notifications_own_select
on public.in_app_notifications for select to authenticated
using (recipient_id = (select auth.uid()));

alter table public.in_app_notifications replica identity full;
do $$ begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'in_app_notifications'
  ) then
    alter publication supabase_realtime add table public.in_app_notifications;
  end if;
end $$;

revoke all on function public.mark_chat_notifications_read(text, uuid)
from public;
grant execute on function public.mark_chat_notifications_read(text, uuid)
to authenticated;
revoke all on function public.update_community_message(uuid, text) from public;
grant execute on function public.update_community_message(uuid, text)
to authenticated;

commit;
