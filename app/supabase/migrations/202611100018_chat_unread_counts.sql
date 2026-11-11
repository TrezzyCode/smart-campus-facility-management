begin;

-- Migration 18: expose exact unread direct-message counts per chat contact.
-- Counts are derived from the recipient's unread notifications, scoped to the
-- matching direct conversation. No message bodies or private data are exposed.

drop function if exists public.list_chat_contacts();

create function public.list_chat_contacts()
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
    left join public.in_app_notifications as notification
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
    left join public.in_app_notifications as notification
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

revoke all on function public.list_chat_contacts() from public;
grant execute on function public.list_chat_contacts() to authenticated;

commit;
