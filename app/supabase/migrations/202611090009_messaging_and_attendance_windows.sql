begin;

create table if not exists public.community_messages (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references public.profiles (id) on delete cascade,
  sender_name text not null,
  body text not null check (char_length(trim(body)) between 1 and 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.direct_conversations (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles (id) on delete cascade,
  staff_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (student_id, staff_id)
);

create table if not exists public.direct_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.direct_conversations (id) on delete cascade,
  sender_id uuid not null references public.profiles (id) on delete cascade,
  sender_name text not null,
  body text not null check (char_length(trim(body)) between 1 and 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists community_messages_created_idx
on public.community_messages (created_at);
create index if not exists direct_messages_conversation_created_idx
on public.direct_messages (conversation_id, created_at);

drop trigger if exists community_messages_set_updated_at
on public.community_messages;
create trigger community_messages_set_updated_at
before update on public.community_messages
for each row execute function public.set_updated_at();

drop trigger if exists direct_messages_set_updated_at
on public.direct_messages;
create trigger direct_messages_set_updated_at
before update on public.direct_messages
for each row execute function public.set_updated_at();

create or replace function public.list_chat_contacts()
returns table (
  id uuid,
  full_name text,
  email text,
  avatar_path text,
  role text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  caller_role public.campus_role := public.current_campus_role();
begin
  if caller_role = 'student' then
    return query
    select profile.id, profile.full_name, profile.email, profile.avatar_path,
      profile.role::text
    from public.profiles as profile
    where profile.role = 'staff' and profile.is_active
    order by profile.full_name;
  elsif caller_role = 'staff' then
    return query
    select profile.id, profile.full_name, profile.email, profile.avatar_path,
      profile.role::text
    from public.profiles as profile
    where profile.role = 'student' and profile.is_active
    order by profile.full_name;
  elsif caller_role = 'admin' then
    return;
  else
    raise exception 'Active campus account required';
  end if;
end;
$$;

create or replace function public.get_or_create_direct_conversation(
  target_user_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller_id uuid := (select auth.uid());
  caller_role public.campus_role := public.current_campus_role();
  target_role public.campus_role;
  target_conversation_id uuid;
  selected_student_id uuid;
  selected_staff_id uuid;
begin
  select role into target_role from public.profiles
  where id = target_user_id and is_active;
  if caller_role = 'student' and target_role = 'staff' then
    selected_student_id := caller_id;
    selected_staff_id := target_user_id;
  elsif caller_role = 'staff' and target_role = 'student' then
    selected_student_id := target_user_id;
    selected_staff_id := caller_id;
  else
    raise exception 'Private messages are only available between students and staff';
  end if;

  insert into public.direct_conversations (student_id, staff_id)
  values (selected_student_id, selected_staff_id)
  on conflict (student_id, staff_id) do update
    set student_id = excluded.student_id
  returning id into target_conversation_id;
  return target_conversation_id;
end;
$$;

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
  where id = (select auth.uid()) and role = 'student' and is_active;
  if profile.id is null then
    raise exception 'Student access required';
  end if;
  insert into public.community_messages (sender_id, sender_name, body)
  values (profile.id, profile.full_name, trim(message_body))
  returning * into created_message;
  return created_message;
end;
$$;

create or replace function public.update_community_message(
  target_message_id uuid,
  message_body text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.community_messages set body = trim(message_body)
  where id = target_message_id and sender_id = (select auth.uid());
  if not found then raise exception 'Message not found or not authorized'; end if;
end;
$$;

create or replace function public.delete_community_message(target_message_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.community_messages
  where id = target_message_id
    and (
      sender_id = (select auth.uid()) or
      public.current_campus_role() = 'admin'
    );
  if not found then raise exception 'Message not found or not authorized'; end if;
end;
$$;

create or replace function public.send_direct_message(
  target_conversation_id uuid,
  message_body text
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
    select 1 from public.direct_conversations
    where id = target_conversation_id
      and (student_id = (select auth.uid()) or staff_id = (select auth.uid()))
  ) then
    raise exception 'Conversation not found or not authorized';
  end if;
  select * into profile from public.profiles where id = (select auth.uid());
  insert into public.direct_messages (
    conversation_id, sender_id, sender_name, body
  ) values (
    target_conversation_id, profile.id, profile.full_name, trim(message_body)
  ) returning * into created_message;
  return created_message;
end;
$$;

create or replace function public.update_direct_message(
  target_message_id uuid,
  message_body text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.direct_messages set body = trim(message_body)
  where id = target_message_id and sender_id = (select auth.uid());
  if not found then raise exception 'Message not found or not authorized'; end if;
end;
$$;

create or replace function public.delete_direct_message(target_message_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.direct_messages
  where id = target_message_id and sender_id = (select auth.uid());
  if not found then raise exception 'Message not found or not authorized'; end if;
end;
$$;

create or replace function public.create_attendance_session(
  session_room_id text,
  session_schedule_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  generated_code text;
  selected_room public.campus_rooms;
  selected_schedule public.class_schedules;
  created_session public.attendance_sessions;
  local_now timestamp := now() at time zone 'Asia/Kuala_Lumpur';
  class_start timestamp;
  class_end timestamp;
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;
  if session_schedule_id is null then raise exception 'Choose a scheduled class'; end if;
  select * into selected_room from public.campus_rooms
  where id = session_room_id and is_active;
  select * into selected_schedule from public.class_schedules
  where id = session_schedule_id and is_active;
  if selected_room.id is null or selected_schedule.id is null then
    raise exception 'Room or schedule not found';
  end if;
  if selected_schedule.room_id <> session_room_id then
    raise exception 'The selected schedule belongs to another room';
  end if;
  if selected_schedule.created_by <> (select auth.uid()) and
      public.current_campus_role() <> 'admin' then
    raise exception 'You can only take attendance for your own class';
  end if;

  class_start := local_now::date + selected_schedule.starts_at;
  class_end := local_now::date + selected_schedule.ends_at;
  if extract(isodow from local_now) <> selected_schedule.weekday or
      local_now < class_start - interval '3 hours' or
      local_now >= class_end then
    raise exception 'Attendance code can only be generated from three hours before class until class ends';
  end if;

  update public.attendance_sessions set ended_at = now()
  where created_by = (select auth.uid())
    and ended_at is null and expires_at > now();
  loop
    generated_code := lpad(floor(random() * 1000000)::integer::text, 6, '0');
    exit when not exists (
      select 1 from public.attendance_sessions where code = generated_code
    );
  end loop;
  insert into public.attendance_sessions (
    code, created_by, room_id, schedule_id, location, schedule_label, expires_at
  ) values (
    generated_code, (select auth.uid()), selected_room.id, selected_schedule.id,
    selected_room.block || ' · ' || selected_room.code || ' · ' || selected_room.name,
    selected_schedule.title || ' · ' ||
      to_char(selected_schedule.starts_at, 'HH24:MI') || '–' ||
      to_char(selected_schedule.ends_at, 'HH24:MI'),
    class_end at time zone 'Asia/Kuala_Lumpur'
  ) returning * into created_session;
  return to_jsonb(created_session);
end;
$$;

create or replace function public.check_in_attendance(
  session_code text,
  student_device_name text,
  student_local_ip inet default null
)
returns table (
  session_id uuid,
  location text,
  schedule_label text,
  checked_in_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_session public.attendance_sessions;
  selected_schedule public.class_schedules;
  recorded_at timestamptz;
  local_now timestamp := now() at time zone 'Asia/Kuala_Lumpur';
  class_start timestamp;
  class_end timestamp;
begin
  if public.current_campus_role() <> 'student' then
    raise exception 'Student access required';
  end if;
  select attendance_sessions.* into target_session
  from public.attendance_sessions
  where attendance_sessions.code = trim(session_code)
    and attendance_sessions.ended_at is null;
  if target_session.id is null then raise exception 'Attendance session not found'; end if;
  if target_session.expires_at <= now() then raise exception 'Attendance session has expired'; end if;
  select * into selected_schedule from public.class_schedules
  where id = target_session.schedule_id and is_active;
  if selected_schedule.id is null or
      not public.is_schedule_member(selected_schedule.id) then
    raise exception 'You are not enrolled in this class';
  end if;
  class_start := local_now::date + selected_schedule.starts_at;
  class_end := local_now::date + selected_schedule.ends_at;
  if extract(isodow from local_now) <> selected_schedule.weekday or
      local_now < class_start or local_now >= class_end then
    raise exception 'Students can only check in during the scheduled class time';
  end if;

  perform pg_advisory_xact_lock(
    hashtextextended(
      selected_schedule.id::text || ':' || (select auth.uid())::text || ':' ||
      local_now::date::text, 0
    )
  );
  if exists (
    select 1 from public.attendance_records as existing_record
    join public.attendance_sessions as existing_session
      on existing_session.id = existing_record.session_id
    where existing_session.schedule_id = selected_schedule.id
      and existing_record.student_id = (select auth.uid())
      and (existing_session.starts_at at time zone 'Asia/Kuala_Lumpur')::date =
        local_now::date
  ) then
    raise exception 'Attendance already recorded';
  end if;
  insert into public.attendance_records (
    session_id, student_id, device_name, local_ip
  ) values (
    target_session.id, (select auth.uid()),
    left(coalesce(nullif(trim(student_device_name), ''), 'Unknown device'), 120),
    student_local_ip
  ) returning attendance_records.checked_in_at into recorded_at;
  return query select target_session.id, target_session.location,
    target_session.schedule_label, recorded_at;
end;
$$;

alter table public.community_messages enable row level security;
alter table public.direct_conversations enable row level security;
alter table public.direct_messages enable row level security;
revoke all on table public.community_messages from anon, authenticated;
revoke all on table public.direct_conversations from anon, authenticated;
revoke all on table public.direct_messages from anon, authenticated;
grant select on table public.community_messages to authenticated;
grant select on table public.direct_conversations to authenticated;
grant select on table public.direct_messages to authenticated;

create policy community_messages_student_admin_select
on public.community_messages for select to authenticated using (
  public.current_campus_role() in ('student', 'admin')
);
create policy direct_conversations_participant_select
on public.direct_conversations for select to authenticated using (
  student_id = (select auth.uid()) or staff_id = (select auth.uid())
);
create policy direct_messages_participant_select
on public.direct_messages for select to authenticated using (
  exists (
    select 1 from public.direct_conversations as conversation
    where conversation.id = direct_messages.conversation_id
      and (
        conversation.student_id = (select auth.uid()) or
        conversation.staff_id = (select auth.uid())
      )
  )
);

alter table public.community_messages replica identity full;
alter table public.direct_messages replica identity full;
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'community_messages'
  ) then alter publication supabase_realtime add table public.community_messages; end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'direct_messages'
  ) then alter publication supabase_realtime add table public.direct_messages; end if;
end;
$$;

revoke all on function public.list_chat_contacts() from public;
revoke all on function public.get_or_create_direct_conversation(uuid) from public;
revoke all on function public.send_community_message(text) from public;
revoke all on function public.update_community_message(uuid, text) from public;
revoke all on function public.delete_community_message(uuid) from public;
revoke all on function public.send_direct_message(uuid, text) from public;
revoke all on function public.update_direct_message(uuid, text) from public;
revoke all on function public.delete_direct_message(uuid) from public;
grant execute on function public.list_chat_contacts() to authenticated;
grant execute on function public.get_or_create_direct_conversation(uuid) to authenticated;
grant execute on function public.send_community_message(text) to authenticated;
grant execute on function public.update_community_message(uuid, text) to authenticated;
grant execute on function public.delete_community_message(uuid) to authenticated;
grant execute on function public.send_direct_message(uuid, text) to authenticated;
grant execute on function public.update_direct_message(uuid, text) to authenticated;
grant execute on function public.delete_direct_message(uuid) to authenticated;

commit;
