begin;

-- Migration 19: persist the sender role for Student Community messages.
-- This lets every client identify Admin-authored posts without trusting names.

alter table public.community_messages
  add column if not exists sender_role text;

update public.community_messages as message
set sender_role = profile.role::text
from public.profiles as profile
where profile.id = message.sender_id
  and message.sender_role is distinct from profile.role::text;

alter table public.community_messages
  alter column sender_role set not null;

alter table public.community_messages
  drop constraint if exists community_messages_sender_role_check;

alter table public.community_messages
  add constraint community_messages_sender_role_check
  check (sender_role in ('student', 'staff', 'admin'));

create or replace function public.send_community_message(message_body text)
returns public.community_messages
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_message public.community_messages;
  profile public.profiles;
begin
  select * into profile
  from public.profiles
  where id = (select auth.uid())
    and role in ('student', 'admin')
    and is_active;

  if profile.id is null then
    raise exception 'Student or Admin access required';
  end if;

  insert into public.community_messages (
    sender_id, sender_name, sender_role, body
  ) values (
    profile.id, profile.full_name, profile.role::text, trim(message_body)
  )
  returning * into created_message;

  return created_message;
end;
$$;

create or replace function public.send_community_attachment(
  attachment_path text,
  attachment_name text,
  attachment_type text,
  attachment_size bigint
)
returns public.community_messages
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_message public.community_messages;
  profile public.profiles;
begin
  select * into profile
  from public.profiles
  where id = (select auth.uid())
    and role in ('student', 'admin')
    and is_active;

  if profile.id is null then
    raise exception 'Student or Admin access required';
  end if;

  if attachment_path not like profile.id::text || '/%'
      or attachment_type not in ('image', 'file')
      or attachment_size <= 0
      or attachment_size > 10485760 then
    raise exception 'Invalid attachment';
  end if;

  insert into public.community_messages (
    sender_id, sender_name, sender_role, body,
    attachment_path, attachment_name, attachment_type, attachment_size
  ) values (
    profile.id, profile.full_name, profile.role::text,
    'Attachment: ' || left(attachment_name, 180),
    attachment_path, left(attachment_name, 255), attachment_type, attachment_size
  )
  returning * into created_message;

  return created_message;
end;
$$;

commit;
