begin;

alter table public.announcements
add column if not exists updated_at timestamptz not null default now();

drop function if exists public.get_unread_announcements();
create function public.get_unread_announcements()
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
  where announcement.is_active
    and announcement.published_at <= now()
    and (announcement.expires_at is null or announcement.expires_at > now())
    and not exists (
      select 1 from public.announcement_reads as read_receipt
      where read_receipt.announcement_id = announcement.id
        and read_receipt.user_id = (select auth.uid())
    )
  order by
    case announcement.priority
      when 'urgent' then 0
      when 'important' then 1
      else 2
    end,
    announcement.published_at desc;
$$;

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

  -- An edited announcement becomes unread so students see the correction.
  delete from public.announcement_reads
  where announcement_id = target_announcement_id;

  return changed_announcement;
end;
$$;

create or replace function public.delete_announcement(
  target_announcement_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;

  delete from public.announcements
  where id = target_announcement_id;

  if not found then
    raise exception 'Announcement not found';
  end if;
end;
$$;

alter table public.announcements replica identity full;

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'announcements'
  ) then
    alter publication supabase_realtime add table public.announcements;
  end if;
end;
$$;

revoke all on function public.update_announcement(uuid, text, text, text)
from public;
revoke all on function public.delete_announcement(uuid) from public;
grant execute on function public.update_announcement(uuid, text, text, text)
to authenticated;
grant execute on function public.delete_announcement(uuid) to authenticated;
grant execute on function public.get_unread_announcements() to authenticated;

commit;

