begin;

-- Student community members and administrators can publish posts. Admins keep
-- the update/delete moderation rights introduced by migration 10.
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
  select * into profile from public.profiles
  where id = (select auth.uid())
    and role in ('student', 'admin')
    and is_active;
  if profile.id is null then
    raise exception 'Student community access required';
  end if;
  if char_length(trim(message_body)) < 1 then
    raise exception 'Message cannot be empty';
  end if;
  insert into public.community_messages (sender_id, sender_name, body)
  values (profile.id, profile.full_name, trim(message_body))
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
  select * into profile from public.profiles
  where id = (select auth.uid())
    and role in ('student', 'admin')
    and is_active;
  if profile.id is null then
    raise exception 'Student community access required';
  end if;
  if attachment_path not like profile.id::text || '/%' or
      attachment_type not in ('image', 'file') or
      attachment_size <= 0 or attachment_size > 10485760 then
    raise exception 'Invalid attachment';
  end if;
  insert into public.community_messages (
    sender_id, sender_name, body, attachment_path,
    attachment_name, attachment_type, attachment_size
  ) values (
    profile.id, profile.full_name, 'Attachment: ' || left(attachment_name, 180),
    attachment_path, left(attachment_name, 255), attachment_type, attachment_size
  ) returning * into created_message;
  return created_message;
end;
$$;

-- Opening or dismissing one banner marks only that notification as read.
create or replace function public.mark_notification_read(
  target_notification_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.in_app_notifications
  set is_read = true
  where id = target_notification_id
    and recipient_id = (select auth.uid());
end;
$$;

-- Students may correct or remove their own report only before facilities work
-- starts. Staff status changes remain handled by the existing status RPC.
create or replace function public.update_maintenance_request(
  target_request_id uuid,
  request_location text,
  request_description text,
  request_photo_path text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.maintenance_requests
  set location = trim(request_location),
      description = trim(request_description),
      photo_path = nullif(trim(request_photo_path), '')
  where id = target_request_id
    and student_id = (select auth.uid())
    and status = 'submitted';
  if not found then
    raise exception 'Only your submitted reports can be edited';
  end if;
end;
$$;

create or replace function public.delete_maintenance_request(
  target_request_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.maintenance_requests
  where id = target_request_id
    and student_id = (select auth.uid())
    and status = 'submitted';
  if not found then
    raise exception 'Only your submitted reports can be deleted';
  end if;
end;
$$;

revoke all on function public.send_community_message(text) from public;
revoke all on function public.send_community_attachment(text, text, text, bigint) from public;
revoke all on function public.mark_notification_read(uuid) from public;
revoke all on function public.update_maintenance_request(uuid, text, text, text) from public;
revoke all on function public.delete_maintenance_request(uuid) from public;

grant execute on function public.send_community_message(text) to authenticated;
grant execute on function public.send_community_attachment(text, text, text, bigint) to authenticated;
grant execute on function public.mark_notification_read(uuid) to authenticated;
grant execute on function public.update_maintenance_request(uuid, text, text, text) to authenticated;
grant execute on function public.delete_maintenance_request(uuid) to authenticated;

commit;
