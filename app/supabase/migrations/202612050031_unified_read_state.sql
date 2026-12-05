begin;

-- Version every content edit, including dashboard SQL edits outside the RPC.
create or replace function public.version_announcement_content()
returns trigger language plpgsql set search_path = '' as $$
begin
  if (new.title, new.message, new.priority) is distinct from (old.title, old.message, old.priority) then
    new.updated_at := greatest(clock_timestamp(), old.updated_at + interval '1 microsecond');
  else
    new.updated_at := old.updated_at;
  end if;
  return new;
end;
$$;
drop trigger if exists version_announcement_content on public.announcements;
create trigger version_announcement_content before update on public.announcements
for each row execute function public.version_announcement_content();

-- One transaction acknowledges the displayed announcement version and its badge.
-- The row lock serializes this operation with edits, so an old modal cannot
-- acknowledge a newer correction published while it was open.
create or replace function public.mark_announcement_version_read(
  target_announcement_id uuid,
  expected_updated_at timestamptz default null
)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  item public.announcements;
  caller uuid := (select auth.uid());
begin
  if caller is null or public.current_campus_role() is null then
    raise exception 'Active campus account required';
  end if;
  select * into item from public.announcements
  where id = target_announcement_id and is_active and published_at <= now()
    and (expires_at is null or expires_at > now()) for update;
  if not found then raise exception 'Announcement is no longer available'; end if;
  if expected_updated_at is not null and item.updated_at <> expected_updated_at then
    return false;
  end if;
  insert into public.announcement_reads(announcement_id, user_id, read_at)
  values (item.id, caller, greatest(clock_timestamp(), item.updated_at))
  on conflict (announcement_id, user_id) do update set read_at = excluded.read_at;
  update public.in_app_notifications set is_read = true
  where recipient_id = caller and kind = 'announcement' and entity_id = item.id;
  return true;
end;
$$;

create or replace function public.mark_announcement_read(target_announcement_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.mark_announcement_version_read(target_announcement_id, null);
end;
$$;

create or replace function public.mark_notification_read(target_notification_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare notice public.in_app_notifications;
begin
  if public.current_campus_role() is null then raise exception 'Active campus account required'; end if;
  -- Do not lock the notification before the announcement (same lock order as edits).
  select * into notice from public.in_app_notifications
  where id = target_notification_id and recipient_id = (select auth.uid());
  if not found then return; end if;
  if notice.kind = 'announcement' then
    perform public.mark_announcement_version_read(notice.entity_id, null);
  else
    update public.in_app_notifications set is_read = true
    where id = notice.id and recipient_id = (select auth.uid());
  end if;
end;
$$;

-- Only notifications for messages actually loaded by the active chat are sent.
-- Notifications arriving after this bounded request remain unread.
create or replace function public.mark_visible_chat_notifications_read(target_notification_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
begin
  if public.current_campus_role() is null then raise exception 'Active campus account required'; end if;
  if cardinality(target_notification_ids) > 500 then raise exception 'Too many notifications'; end if;
  update public.in_app_notifications set is_read = true
  where id = any(target_notification_ids) and recipient_id = (select auth.uid())
    and kind in ('community_message', 'direct_message') and not is_read;
end;
$$;

-- Keep legacy clients safe: this RPC may acknowledge chats, never announcements.
create or replace function public.mark_chat_notifications_read(
  notification_kind text, target_conversation_id uuid default null
)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if public.current_campus_role() is null then raise exception 'Active campus account required'; end if;
  if notification_kind not in ('community_message', 'direct_message') then
    raise exception 'Chat notification kind required';
  end if;
  if notification_kind = 'direct_message' and target_conversation_id is null then
    raise exception 'Conversation required';
  end if;
  update public.in_app_notifications set is_read = true
  where recipient_id = (select auth.uid()) and kind = notification_kind
    and (notification_kind = 'community_message' or conversation_id = target_conversation_id);
end;
$$;

-- Editing content is a new unread version. Metadata-only updates do not
-- resurrect a badge. Retiring / expiring a notice removes it from the feed.
create or replace function public.notify_announcement()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    delete from public.in_app_notifications where kind = 'announcement' and entity_id = old.id;
    return old;
  end if;
  if tg_op = 'UPDATE' then
    if (new.title, new.message, new.priority) is not distinct from (old.title, old.message, old.priority) then
      return new;
    end if;
    delete from public.announcement_reads where announcement_id = new.id;
    update public.in_app_notifications set title = new.title,
      body = left(new.message, 180), is_read = false
    where kind = 'announcement' and entity_id = new.id;
  end if;
  insert into public.in_app_notifications(recipient_id, kind, title, body, entity_id)
  select p.id, 'announcement', new.title, left(new.message, 180), new.id
  from public.profiles p where p.is_active and p.role = 'student'
    and not exists (select 1 from public.in_app_notifications n
      where n.recipient_id = p.id and n.kind = 'announcement' and n.entity_id = new.id);
  return new;
end;
$$;

-- Canonical, recipient-scoped feed for every surface, including contact badges.
-- Resolved topics and unavailable/expired entities cannot contribute red dots.
create or replace function public.get_my_notifications(
  before_created_at timestamptz default null, before_id uuid default null
)
returns setof public.in_app_notifications
language sql stable security definer set search_path = '' as $$
  select n.* from public.in_app_notifications n
  where n.recipient_id = (select auth.uid()) and not n.is_read
    and public.current_campus_role() is not null
    and (before_created_at is null or (n.created_at, n.id) < (before_created_at, before_id))
    and (n.kind <> 'announcement' or exists (
      select 1 from public.announcements a where a.id = n.entity_id and a.is_active
        and a.published_at <= now() and (a.expires_at is null or a.expires_at > now())))
    and (n.kind <> 'direct_message' or exists (
      select 1 from public.direct_conversations c where c.id = n.conversation_id and c.status = 'open'
        and (c.student_id = (select auth.uid()) or c.staff_id = (select auth.uid()))))
    and (n.kind <> 'community_message' or (public.current_campus_role() in ('student','admin') and exists (
      select 1 from public.community_messages m where m.id = n.entity_id)))
  order by n.created_at desc, n.id;
$$;

-- Old receipts predating a content version cannot acknowledge that version.
delete from public.announcement_reads r using public.announcements a
where a.id = r.announcement_id and r.read_at < a.updated_at;

-- Repair older clients' partially completed announcement writes, in both
-- directions. Edits already reset is_read and delete receipts in migration 7.
insert into public.announcement_reads(announcement_id, user_id, read_at)
select distinct n.entity_id, n.recipient_id, now()
from public.in_app_notifications n join public.announcements a on a.id = n.entity_id
where n.kind = 'announcement' and n.is_read
on conflict (announcement_id, user_id) do nothing;

update public.in_app_notifications n set is_read = true
from public.announcement_reads r
where n.kind = 'announcement' and n.entity_id = r.announcement_id
  and n.recipient_id = r.user_id and not n.is_read;

update public.in_app_notifications n set is_read = true
from public.direct_conversations c where n.kind = 'direct_message'
  and n.conversation_id = c.id and c.status = 'resolved' and not n.is_read;

revoke all on function public.mark_announcement_version_read(uuid,timestamptz) from public;
revoke all on function public.mark_visible_chat_notifications_read(uuid[]) from public;
revoke all on function public.get_my_notifications(timestamptz,uuid) from public;
grant execute on function public.mark_announcement_version_read(uuid,timestamptz) to authenticated;
grant execute on function public.mark_visible_chat_notifications_read(uuid[]) to authenticated;
grant execute on function public.get_my_notifications(timestamptz,uuid) to authenticated;

-- Contact badges use exactly the same eligible notification set as the shell.
create or replace function public.list_chat_contacts()
returns table (
  id uuid,
  full_name text,
  email text,
  avatar_path text,
  role text,
  unread_count bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  caller_id uuid := (select auth.uid());
  caller_role public.campus_role := public.current_campus_role();
begin
  if caller_role = 'student' then
    return query
    select
      profile.id,
      profile.full_name,
      profile.email,
      profile.avatar_path,
      profile.role::text,
      count(notification.id)::bigint as unread_count
    from public.profiles as profile
    left join public.direct_conversations as conversation
      on conversation.student_id = caller_id
      and conversation.staff_id = profile.id
    left join public.get_my_notifications() as notification
      on notification.conversation_id = conversation.id
      and notification.recipient_id = caller_id
      and notification.kind = 'direct_message'
      and not notification.is_read
    where profile.role = 'staff' and profile.is_active
    group by profile.id, profile.full_name, profile.email,
      profile.avatar_path, profile.role
    order by profile.full_name;
  elsif caller_role = 'staff' then
    return query
    select
      profile.id,
      profile.full_name,
      profile.email,
      profile.avatar_path,
      profile.role::text,
      count(notification.id)::bigint as unread_count
    from public.profiles as profile
    left join public.direct_conversations as conversation
      on conversation.staff_id = caller_id
      and conversation.student_id = profile.id
    left join public.get_my_notifications() as notification
      on notification.conversation_id = conversation.id
      and notification.recipient_id = caller_id
      and notification.kind = 'direct_message'
      and not notification.is_read
    where profile.role = 'student' and profile.is_active
    group by profile.id, profile.full_name, profile.email,
      profile.avatar_path, profile.role
    order by profile.full_name;
  elsif caller_role = 'admin' then
    return;
  else
    raise exception 'Active campus account required';
  end if;
end;
$$;

-- Let the content-change trigger own receipt invalidation.
create or replace function public.update_announcement(
  target_announcement_id uuid,
  announcement_title text,
  announcement_message text,
  announcement_priority text
)
returns public.announcements
language plpgsql
security definer
set search_path = ''
as $$
declare
  changed_announcement public.announcements;
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;
  if char_length(trim(announcement_title)) not between 3 and 120 or
      char_length(trim(announcement_message)) not between 3 and 1200 then
    raise exception 'Announcement title or message is invalid';
  end if;
  if announcement_priority not in ('normal', 'important', 'urgent') then
    raise exception 'Invalid announcement priority';
  end if;

  update public.announcements
  set title = trim(announcement_title),
      message = trim(announcement_message),
      priority = announcement_priority,
      updated_at = now()
  where id = target_announcement_id
    and is_active
  returning * into changed_announcement;

  if changed_announcement.id is null then
    raise exception 'Announcement not found';
  end if;

  return changed_announcement;
end;
$$;


-- Acknowledged notifications waiting for Cron must not be pushed later.
create or replace function public.cancel_acknowledged_push()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.is_read and not old.is_read then
    update public.notification_push_queue set delivered_at = now(), claimed_until = null,
      last_error = 'Acknowledged before delivery'
    where notification_id = new.id and delivered_at is null;
  end if;
  return new;
end;
$$;
drop trigger if exists cancel_acknowledged_push on public.in_app_notifications;
create trigger cancel_acknowledged_push after update of is_read on public.in_app_notifications
for each row execute function public.cancel_acknowledged_push();
update public.notification_push_queue q set delivered_at = now(), claimed_until = null,
  last_error = 'Acknowledged before delivery'
from public.in_app_notifications n
where n.id = q.notification_id and n.is_read and q.delivered_at is null;

create or replace function public.get_unread_announcements()
returns table (
  id uuid,
  title text,
  message text,
  priority text,
  published_at timestamptz,
  updated_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    announcement.id,
    announcement.title,
    announcement.message,
    announcement.priority,
    announcement.published_at,
    announcement.updated_at
  from public.announcements as announcement
  where public.current_campus_role() is not null and announcement.is_active
    and announcement.published_at <= now()
    and (announcement.expires_at is null or announcement.expires_at > now())
    and not exists (
      select 1 from public.announcement_reads as read_receipt
      where read_receipt.announcement_id = announcement.id
        and read_receipt.user_id = (select auth.uid())
        and read_receipt.read_at >= announcement.updated_at
    )
  order by
    case announcement.priority
      when 'urgent' then 0
      when 'important' then 1
      else 2
    end,
    announcement.published_at desc;
$$;


commit;
