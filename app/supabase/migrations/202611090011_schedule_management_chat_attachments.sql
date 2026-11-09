begin;

create or replace function public.list_visible_class_schedules()
returns table (
  id uuid,
  title text,
  room_id text,
  room_code text,
  room_name text,
  block text,
  weekday smallint,
  starts_at time,
  ends_at time,
  teacher_full_name text,
  created_by uuid,
  can_manage boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select schedule.id, schedule.title, schedule.room_id,
    room.code, room.name, room.block, schedule.weekday,
    schedule.starts_at, schedule.ends_at,
    coalesce(nullif(trim(teacher.full_name), ''), left(teacher.email, 5)),
    schedule.created_by,
    schedule.created_by = (select auth.uid()) or
      public.current_campus_role() = 'admin'
  from public.class_schedules as schedule
  join public.campus_rooms as room on room.id = schedule.room_id
  join public.profiles as teacher on teacher.id = schedule.created_by
  where schedule.is_active
    and (
      public.current_campus_role() in ('staff', 'admin') or
      public.is_schedule_member(schedule.id)
    )
  order by schedule.weekday, schedule.starts_at, schedule.title;
$$;

create or replace function public.get_schedule_student_ids(
  target_schedule_id uuid
)
returns setof uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.class_schedules as schedule
    where schedule.id = target_schedule_id
      and (
        schedule.created_by = (select auth.uid()) or
        public.current_campus_role() = 'admin'
      )
  ) then
    raise exception 'Class not found or not authorized';
  end if;
  return query
  select enrollment.student_id
  from public.class_enrollments as enrollment
  where enrollment.schedule_id = target_schedule_id
  order by enrollment.created_at;
end;
$$;

create or replace function public.update_class_schedule_with_students(
  target_schedule_id uuid,
  class_title text,
  target_room_id text,
  class_weekday smallint,
  class_start time,
  class_end time,
  student_ids uuid[]
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  requested_count integer;
  valid_count integer;
begin
  if not exists (
    select 1 from public.class_schedules as schedule
    where schedule.id = target_schedule_id
      and (
        schedule.created_by = (select auth.uid()) or
        public.current_campus_role() = 'admin'
      )
  ) then raise exception 'Class not found or not authorized'; end if;
  if char_length(trim(class_title)) < 2 then
    raise exception 'Course title is required';
  end if;
  if class_weekday not between 1 and 7 or class_end <= class_start then
    raise exception 'Choose a valid day and time range';
  end if;
  if not exists (
    select 1 from public.campus_rooms as room
    where room.id = target_room_id and room.is_active
  ) then raise exception 'Room not found'; end if;
  if exists (
    select 1 from public.class_schedules as schedule
    where schedule.id <> target_schedule_id
      and schedule.room_id = target_room_id
      and schedule.weekday = class_weekday
      and schedule.is_active
      and schedule.starts_at < class_end
      and schedule.ends_at > class_start
  ) then raise exception 'This room already has a class during that time'; end if;

  requested_count := coalesce(array_length(student_ids, 1), 0);
  select count(*) into valid_count
  from public.profiles as profile
  where profile.id = any(coalesce(student_ids, array[]::uuid[]))
    and profile.role = 'student' and profile.is_active;
  if requested_count = 0 or valid_count <> requested_count then
    raise exception 'Choose at least one valid student';
  end if;

  update public.class_schedules as schedule set
    title = trim(class_title), room_id = target_room_id,
    weekday = class_weekday, starts_at = class_start, ends_at = class_end
  where schedule.id = target_schedule_id;
  delete from public.class_enrollments as enrollment
  where enrollment.schedule_id = target_schedule_id;
  insert into public.class_enrollments (schedule_id, student_id, enrolled_by)
  select target_schedule_id, selected_id, (select auth.uid())
  from unnest(student_ids) as selected_id;
end;
$$;

create or replace function public.delete_class_schedule(
  target_schedule_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.class_schedules as schedule
  where schedule.id = target_schedule_id
    and (
      schedule.created_by = (select auth.uid()) or
      public.current_campus_role() = 'admin'
    );
  if not found then raise exception 'Class not found or not authorized'; end if;
end;
$$;

create or replace function public.create_attendance_session_for_schedule(
  target_schedule_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  selected_schedule public.class_schedules;
begin
  select * into selected_schedule
  from public.class_schedules as schedule
  where schedule.id = target_schedule_id and schedule.is_active;
  if selected_schedule.id is null then raise exception 'Class not found'; end if;
  return public.create_attendance_session(
    selected_schedule.room_id,
    selected_schedule.id
  );
end;
$$;

alter table public.community_messages
  add column if not exists attachment_path text,
  add column if not exists attachment_name text,
  add column if not exists attachment_type text,
  add column if not exists attachment_size bigint;
alter table public.direct_messages
  add column if not exists attachment_path text,
  add column if not exists attachment_name text,
  add column if not exists attachment_type text,
  add column if not exists attachment_size bigint;

alter table public.community_messages
  drop constraint if exists community_messages_attachment_type_check;
alter table public.community_messages
  add constraint community_messages_attachment_type_check
  check (attachment_type is null or attachment_type in ('image', 'file'));
alter table public.direct_messages
  drop constraint if exists direct_messages_attachment_type_check;
alter table public.direct_messages
  add constraint direct_messages_attachment_type_check
  check (attachment_type is null or attachment_type in ('image', 'file'));

insert into storage.buckets (id, name, public, file_size_limit)
values ('chat-attachments', 'chat-attachments', false, 10485760)
on conflict (id) do update set public = false, file_size_limit = 10485760;

create or replace function public.can_access_chat_attachment(object_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.community_messages as message
    where message.attachment_path = object_name
      and public.current_campus_role() in ('student', 'admin')
  ) or exists (
    select 1
    from public.direct_messages as message
    join public.direct_conversations as conversation
      on conversation.id = message.conversation_id
    where message.attachment_path = object_name
      and (
        conversation.student_id = (select auth.uid()) or
        conversation.staff_id = (select auth.uid())
      )
  );
$$;

drop policy if exists chat_attachments_owner_insert on storage.objects;
create policy chat_attachments_owner_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'chat-attachments' and
  (storage.foldername(name))[1] = (select auth.uid())::text
);
drop policy if exists chat_attachments_participant_select on storage.objects;
create policy chat_attachments_participant_select
on storage.objects for select to authenticated
using (
  bucket_id = 'chat-attachments' and
  public.can_access_chat_attachment(name)
);
drop policy if exists chat_attachments_owner_delete on storage.objects;
create policy chat_attachments_owner_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'chat-attachments' and
  (storage.foldername(name))[1] = (select auth.uid())::text
);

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
  where id = (select auth.uid()) and role = 'student' and is_active;
  if profile.id is null then raise exception 'Student access required'; end if;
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

create or replace function public.send_direct_attachment(
  target_conversation_id uuid,
  attachment_path text,
  attachment_name text,
  attachment_type text,
  attachment_size bigint
)
returns public.direct_messages
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_message public.direct_messages;
  profile public.profiles;
begin
  if not exists (
    select 1 from public.direct_conversations as conversation
    where conversation.id = target_conversation_id
      and (
        conversation.student_id = (select auth.uid()) or
        conversation.staff_id = (select auth.uid())
      )
  ) then raise exception 'Conversation not found or not authorized'; end if;
  select * into profile from public.profiles where id = (select auth.uid());
  if attachment_path not like profile.id::text || '/%' or
      attachment_type not in ('image', 'file') or
      attachment_size <= 0 or attachment_size > 10485760 then
    raise exception 'Invalid attachment';
  end if;
  insert into public.direct_messages (
    conversation_id, sender_id, sender_name, body, attachment_path,
    attachment_name, attachment_type, attachment_size
  ) values (
    target_conversation_id, profile.id, profile.full_name,
    'Attachment: ' || left(attachment_name, 180), attachment_path,
    left(attachment_name, 255), attachment_type, attachment_size
  ) returning * into created_message;
  return created_message;
end;
$$;

create or replace function public.notify_community_message()
returns trigger language plpgsql security definer set search_path = '' as $$
declare message_preview text;
begin
  if tg_op = 'DELETE' then
    delete from public.in_app_notifications
    where kind = 'community_message' and entity_id = old.id;
    return old;
  end if;
  message_preview := coalesce(
    case when new.attachment_path is not null then 'Sent an attachment' end,
    nullif(left(new.body, 180), ''), 'New message'
  );
  if tg_op = 'INSERT' then
    insert into public.in_app_notifications (
      recipient_id, kind, title, body, entity_id
    ) select profile.id, 'community_message', 'Student community',
      new.sender_name || ': ' || message_preview, new.id
    from public.profiles as profile
    where profile.is_active and profile.role in ('student', 'admin')
      and profile.id <> new.sender_id;
    return new;
  elsif tg_op = 'UPDATE' then
    update public.in_app_notifications
    set body = new.sender_name || ': ' || message_preview
    where kind = 'community_message' and entity_id = new.id;
    return new;
  end if;
  return new;
end;
$$;

create or replace function public.notify_direct_message()
returns trigger language plpgsql security definer set search_path = '' as $$
declare recipient uuid; message_preview text;
begin
  if tg_op = 'DELETE' then
    delete from public.in_app_notifications
    where kind = 'direct_message' and entity_id = old.id;
    return old;
  end if;
  message_preview := coalesce(
    case when new.attachment_path is not null then 'Sent an attachment' end,
    nullif(left(new.body, 180), ''), 'New message'
  );
  if tg_op = 'INSERT' then
    select case when conversation.student_id = new.sender_id
      then conversation.staff_id else conversation.student_id end
    into recipient from public.direct_conversations as conversation
    where conversation.id = new.conversation_id;
    insert into public.in_app_notifications (
      recipient_id, kind, title, body, entity_id, conversation_id
    ) values (
      recipient, 'direct_message', new.sender_name,
      message_preview, new.id, new.conversation_id
    );
    return new;
  elsif tg_op = 'UPDATE' then
    update public.in_app_notifications set body = message_preview
    where kind = 'direct_message' and entity_id = new.id;
    return new;
  end if;
  return new;
end;
$$;

revoke all on function public.list_visible_class_schedules() from public;
revoke all on function public.get_schedule_student_ids(uuid) from public;
revoke all on function public.update_class_schedule_with_students(uuid, text, text, smallint, time, time, uuid[]) from public;
revoke all on function public.delete_class_schedule(uuid) from public;
revoke all on function public.create_attendance_session_for_schedule(uuid) from public;
revoke all on function public.can_access_chat_attachment(text) from public;
revoke all on function public.send_community_attachment(text, text, text, bigint) from public;
revoke all on function public.send_direct_attachment(uuid, text, text, text, bigint) from public;
grant execute on function public.list_visible_class_schedules() to authenticated;
grant execute on function public.get_schedule_student_ids(uuid) to authenticated;
grant execute on function public.update_class_schedule_with_students(uuid, text, text, smallint, time, time, uuid[]) to authenticated;
grant execute on function public.delete_class_schedule(uuid) to authenticated;
grant execute on function public.create_attendance_session_for_schedule(uuid) to authenticated;
grant execute on function public.can_access_chat_attachment(text) to authenticated;
grant execute on function public.send_community_attachment(text, text, text, bigint) to authenticated;
grant execute on function public.send_direct_attachment(uuid, text, text, text, bigint) to authenticated;

commit;

