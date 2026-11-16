begin;

-- Profiles are private to their owner and Admin. Expose only the avatar paths
-- of people whose messages this caller may already read, without exposing
-- their email or other profile fields.
create or replace function public.list_visible_chat_avatars(
  target_sender_ids uuid[]
)
returns table (sender_id uuid, avatar_path text)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  caller_id uuid := (select auth.uid());
  caller_role public.campus_role := public.current_campus_role();
begin
  if caller_id is null or caller_role is null then
    raise exception 'Active account required';
  end if;

  if coalesce(array_length(target_sender_ids, 1), 0) > 1000 then
    raise exception 'Too many sender IDs';
  end if;

  return query
  select profile.id, profile.avatar_path
  from public.profiles as profile
  where profile.id = any(target_sender_ids)
    and (
      profile.id = caller_id
      or (
        caller_role in ('student', 'admin')
        and exists (
          select 1 from public.community_messages as message
          where message.sender_id = profile.id
        )
      )
      or (
        caller_role in ('student', 'staff')
        and exists (
          select 1
          from public.direct_messages as message
          join public.direct_conversations as conversation
            on conversation.id = message.conversation_id
          where message.sender_id = profile.id
            and (conversation.student_id = caller_id
              or conversation.staff_id = caller_id)
        )
      )
    );
end;
$$;

revoke all on function public.list_visible_chat_avatars(uuid[]) from public;
grant execute on function public.list_visible_chat_avatars(uuid[])
  to authenticated;

commit;
