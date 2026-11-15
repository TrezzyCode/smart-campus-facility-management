begin;

-- A contact's badge counts notifications from every topic with that person.
-- Reading the contact must therefore clear every topic for that pair, while
-- never changing another recipient's notifications.
create or replace function public.mark_contact_chat_notifications_read(
  target_user_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller_id uuid := (select auth.uid());
  caller_role public.campus_role := public.current_campus_role();
begin
  if caller_id is null or caller_role not in ('student', 'staff') then
    raise exception 'Active student or staff account required';
  end if;

  update public.in_app_notifications as notice
  set is_read = true
  where notice.recipient_id = caller_id
    and notice.kind = 'direct_message'
    and not notice.is_read
    and exists (
      select 1
      from public.direct_conversations as conversation
      where conversation.id = notice.conversation_id
        and (
          (caller_role = 'student'
            and conversation.student_id = caller_id
            and conversation.staff_id = target_user_id)
          or
          (caller_role = 'staff'
            and conversation.staff_id = caller_id
            and conversation.student_id = target_user_id)
        )
    );
end;
$$;

revoke all on function public.mark_contact_chat_notifications_read(uuid)
  from public;
grant execute on function public.mark_contact_chat_notifications_read(uuid)
  to authenticated;

-- Resolve still expires pending AI work, and now clears unread notices for
-- the finished topic. Both participants see a resolved topic as finished.
create or replace function public.resolve_direct_conversation(
  target_conversation_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.ai_reply_drafts set status = 'expired', updated_at = now()
  where conversation_id = target_conversation_id and status = 'pending_review'
    and exists (
      select 1 from public.direct_conversations
      where id = target_conversation_id
        and (student_id = (select auth.uid()) or staff_id = (select auth.uid()))
    );
  update public.ai_jobs set status = 'expired', completed_at = now()
  where conversation_id = target_conversation_id and status = 'pending_review'
    and exists (
      select 1 from public.direct_conversations
      where id = target_conversation_id
        and (student_id = (select auth.uid()) or staff_id = (select auth.uid()))
    );
  update public.direct_conversations
  set status = 'resolved', resolved_at = now()
  where id = target_conversation_id and status = 'open'
    and (student_id = (select auth.uid()) or staff_id = (select auth.uid()));
  if not found then
    raise exception 'Conversation not found or not authorized';
  end if;

  update public.in_app_notifications
  set is_read = true
  where conversation_id = target_conversation_id
    and kind = 'direct_message'
    and not is_read;
end;
$$;

-- Repair badges left behind by topics resolved before this migration.
update public.in_app_notifications as notice
set is_read = true
from public.direct_conversations as conversation
where notice.conversation_id = conversation.id
  and notice.kind = 'direct_message'
  and not notice.is_read
  and conversation.status = 'resolved';

commit;
