begin;

create or replace function public.campus_current_datetime()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select to_char(
    now() at time zone 'Asia/Kuala_Lumpur',
    'YYYY-MM-DD"T"HH24:MI:SS'
  );
$$;

-- Fix PostgreSQL 42702: the original ON CONFLICT column names collided with
-- the function's TABLE output variables.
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
  recorded_at timestamptz;
begin
  if public.current_campus_role() <> 'student' then
    raise exception 'Student access required';
  end if;

  select attendance_sessions.* into target_session
  from public.attendance_sessions
  where attendance_sessions.code = trim(session_code)
    and attendance_sessions.ended_at is null;

  if target_session.id is null then
    raise exception 'Attendance session not found';
  end if;
  if target_session.expires_at <= now() then
    raise exception 'Attendance session has expired';
  end if;

  insert into public.attendance_records (
    session_id, student_id, device_name, local_ip
  ) values (
    target_session.id,
    (select auth.uid()),
    left(coalesce(nullif(trim(student_device_name), ''), 'Unknown device'), 120),
    student_local_ip
  )
  on conflict on constraint attendance_records_session_id_student_id_key
  do update set
    device_name = excluded.device_name,
    local_ip = excluded.local_ip
  returning attendance_records.checked_in_at into recorded_at;

  return query select
    target_session.id,
    target_session.location,
    target_session.schedule_label,
    recorded_at;
end;
$$;

create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 3 and 120),
  message text not null check (char_length(trim(message)) between 3 and 1200),
  priority text not null default 'normal'
    check (priority in ('normal', 'important', 'urgent')),
  created_by uuid not null references public.profiles (id) on delete cascade,
  published_at timestamptz not null default now(),
  expires_at timestamptz,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  constraint announcement_expiry_after_publish check (
    expires_at is null or expires_at > published_at
  )
);

create table if not exists public.announcement_reads (
  announcement_id uuid not null references public.announcements (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  read_at timestamptz not null default now(),
  primary key (announcement_id, user_id)
);

create index if not exists announcements_current_idx
on public.announcements (published_at desc)
where is_active;

create or replace function public.publish_announcement(
  announcement_title text,
  announcement_message text,
  announcement_priority text default 'important'
)
returns public.announcements
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_announcement public.announcements;
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;
  if announcement_priority not in ('normal', 'important', 'urgent') then
    raise exception 'Invalid announcement priority';
  end if;

  insert into public.announcements (
    title, message, priority, created_by
  ) values (
    trim(announcement_title),
    trim(announcement_message),
    announcement_priority,
    (select auth.uid())
  ) returning * into created_announcement;
  return created_announcement;
end;
$$;

create or replace function public.get_unread_announcements()
returns table (
  id uuid,
  title text,
  message text,
  priority text,
  published_at timestamptz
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
    announcement.published_at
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

create or replace function public.mark_announcement_read(target_announcement_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is null then
    raise exception 'Authentication required';
  end if;
  insert into public.announcement_reads (announcement_id, user_id)
  values (target_announcement_id, (select auth.uid()))
  on conflict on constraint announcement_reads_pkey
  do update set read_at = now();
end;
$$;

alter table public.announcements enable row level security;
alter table public.announcement_reads enable row level security;
revoke all on table public.announcements from anon, authenticated;
revoke all on table public.announcement_reads from anon, authenticated;
grant select on table public.announcements to authenticated;
grant select on table public.announcement_reads to authenticated;

drop policy if exists announcements_authenticated_select on public.announcements;
create policy announcements_authenticated_select
on public.announcements for select to authenticated
using (
  is_active and published_at <= now() and
  (expires_at is null or expires_at > now())
);

drop policy if exists announcement_reads_own_select on public.announcement_reads;
create policy announcement_reads_own_select
on public.announcement_reads for select to authenticated
using (user_id = (select auth.uid()));

revoke all on function public.check_in_attendance(text, text, inet) from public;
revoke all on function public.campus_current_datetime() from public;
revoke all on function public.publish_announcement(text, text, text) from public;
revoke all on function public.get_unread_announcements() from public;
revoke all on function public.mark_announcement_read(uuid) from public;
grant execute on function public.check_in_attendance(text, text, inet) to authenticated;
grant execute on function public.campus_current_datetime() to authenticated;
grant execute on function public.publish_announcement(text, text, text) to authenticated;
grant execute on function public.get_unread_announcements() to authenticated;
grant execute on function public.mark_announcement_read(uuid) to authenticated;

commit;

