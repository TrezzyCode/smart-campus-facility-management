begin;

create table if not exists public.class_schedules (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 2 and 120),
  room_id text not null references public.campus_rooms (id),
  weekday smallint not null check (weekday between 1 and 7),
  starts_at time not null,
  ends_at time not null,
  created_by uuid not null references public.profiles (id) on delete cascade,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint class_schedule_positive_duration check (ends_at > starts_at)
);

create index if not exists class_schedules_day_room_idx
on public.class_schedules (weekday, room_id, starts_at)
where is_active;

drop trigger if exists class_schedules_set_updated_at on public.class_schedules;
create trigger class_schedules_set_updated_at
before update on public.class_schedules
for each row execute function public.set_updated_at();

alter table public.attendance_sessions
  add column if not exists room_id text references public.campus_rooms (id),
  add column if not exists schedule_id uuid references public.class_schedules (id) on delete set null;

create or replace function public.create_class_schedule(
  class_title text,
  target_room_id text,
  class_weekday smallint,
  class_start time,
  class_end time
)
returns public.class_schedules
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_schedule public.class_schedules;
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;
  if trim(class_title) = '' then
    raise exception 'Course title is required';
  end if;
  if class_weekday not between 1 and 7 then
    raise exception 'Choose a valid weekday';
  end if;
  if class_end <= class_start then
    raise exception 'Class end time must be after its start time';
  end if;
  if not exists (
    select 1 from public.campus_rooms
    where id = target_room_id and is_active
  ) then
    raise exception 'Room not found';
  end if;
  if exists (
    select 1 from public.class_schedules
    where room_id = target_room_id
      and weekday = class_weekday
      and is_active
      and starts_at < class_end
      and ends_at > class_start
  ) then
    raise exception 'This room already has a class during that time';
  end if;

  insert into public.class_schedules (
    title, room_id, weekday, starts_at, ends_at, created_by
  ) values (
    trim(class_title), target_room_id, class_weekday, class_start, class_end,
    (select auth.uid())
  ) returning * into created_schedule;
  return created_schedule;
end;
$$;

drop function if exists public.create_attendance_session(text, text);
create function public.create_attendance_session(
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
  display_location text;
  display_schedule text;
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff access required';
  end if;

  select * into selected_room from public.campus_rooms
  where id = session_room_id and is_active;
  if selected_room.id is null then
    raise exception 'Room not found';
  end if;

  if session_schedule_id is not null then
    select * into selected_schedule from public.class_schedules
    where id = session_schedule_id and is_active;
    if selected_schedule.id is null then
      raise exception 'Schedule not found';
    end if;
    if selected_schedule.room_id <> session_room_id then
      raise exception 'The selected schedule belongs to another room';
    end if;
    display_schedule := selected_schedule.title || ' · ' ||
      to_char(selected_schedule.starts_at, 'HH24:MI') || '–' ||
      to_char(selected_schedule.ends_at, 'HH24:MI');
  else
    display_schedule := 'Ad-hoc attendance session';
  end if;
  display_location := selected_room.block || ' · ' || selected_room.code ||
    ' · ' || selected_room.name;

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
    generated_code, (select auth.uid()), selected_room.id,
    selected_schedule.id, display_location, display_schedule,
    clock_timestamp() + interval '15 minutes'
  ) returning * into created_session;

  return to_jsonb(created_session);
end;
$$;

-- Keep the displayed name usable even when no metadata was supplied.
create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  profile_name text;
  email_name text;
begin
  profile_name := nullif(trim(new.raw_user_meta_data ->> 'full_name'), '');
  email_name := split_part(coalesce(new.email, 'Campus user'), '@', 1);
  insert into public.profiles (id, email, full_name)
  values (
    new.id,
    lower(trim(coalesce(new.email, ''))),
    coalesce(profile_name, left(email_name, 5))
  );
  return new;
end;
$$;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'avatars', 'avatars', true, 5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists avatar_public_read on storage.objects;
create policy avatar_public_read on storage.objects for select
using (bucket_id = 'avatars');

drop policy if exists avatar_owner_insert on storage.objects;
create policy avatar_owner_insert on storage.objects for insert to authenticated
with check (
  bucket_id = 'avatars' and
  (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists avatar_owner_update on storage.objects;
create policy avatar_owner_update on storage.objects for update to authenticated
using (
  bucket_id = 'avatars' and
  (storage.foldername(name))[1] = (select auth.uid())::text
)
with check (
  bucket_id = 'avatars' and
  (storage.foldername(name))[1] = (select auth.uid())::text
);

alter table public.class_schedules enable row level security;
revoke all on table public.class_schedules from anon, authenticated;
grant select on table public.class_schedules to authenticated;

drop policy if exists class_schedules_authenticated_select on public.class_schedules;
create policy class_schedules_authenticated_select
on public.class_schedules for select to authenticated using (is_active);

revoke all on function public.create_class_schedule(text, text, smallint, time, time) from public;
revoke all on function public.create_attendance_session(text, uuid) from public;
grant execute on function public.create_class_schedule(text, text, smallint, time, time) to authenticated;
grant execute on function public.create_attendance_session(text, uuid) to authenticated;

commit;

