begin;

do $$
begin
  create type public.campus_role as enum ('student', 'staff', 'admin');
exception
  when duplicate_object then null;
end
$$;

create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text not null unique,
  full_name text not null,
  role public.campus_role not null default 'student',
  student_id text unique,
  staff_id text unique,
  department text,
  avatar_path text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profiles_email_normalized check (email = lower(trim(email))),
  constraint profiles_identity_matches_role check (
    (role = 'student' and staff_id is null)
    or (role in ('staff', 'admin') and student_id is null)
  )
);

create table if not exists public.audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid references public.profiles (id) on delete set null,
  action text not null,
  entity_type text not null,
  entity_id uuid,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists profiles_set_updated_at on public.profiles;
create trigger profiles_set_updated_at
before update on public.profiles
for each row execute function public.set_updated_at();

create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  profile_name text;
begin
  profile_name := nullif(trim(new.raw_user_meta_data ->> 'full_name'), '');

  insert into public.profiles (id, email, full_name)
  values (
    new.id,
    lower(trim(coalesce(new.email, ''))),
    coalesce(profile_name, split_part(coalesce(new.email, 'Campus user'), '@', 1))
  );

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_auth_user();

create or replace function public.current_campus_role()
returns public.campus_role
language sql
stable
security definer
set search_path = ''
as $$
  select role
  from public.profiles
  where id = (select auth.uid()) and is_active;
$$;

create or replace function public.is_campus_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select public.current_campus_role() = 'admin'), false);
$$;

create or replace function public.admin_set_user_access(
  target_user_id uuid,
  target_role public.campus_role,
  target_is_active boolean
)
returns public.profiles
language plpgsql
security definer
set search_path = ''
as $$
declare
  updated_profile public.profiles;
begin
  if not public.is_campus_admin() then
    raise exception 'Administrator access required';
  end if;

  if target_user_id = (select auth.uid()) and
      (target_role <> 'admin' or not target_is_active) then
    raise exception 'An administrator cannot remove their own access';
  end if;

  update public.profiles
  set role = target_role,
      is_active = target_is_active,
      student_id = case when target_role = 'student' then student_id else null end,
      staff_id = case when target_role in ('staff', 'admin') then staff_id else null end
  where id = target_user_id
  returning * into updated_profile;

  if updated_profile.id is null then
    raise exception 'Profile not found';
  end if;

  insert into public.audit_logs (
    actor_id,
    action,
    entity_type,
    entity_id,
    metadata
  ) values (
    (select auth.uid()),
    'user_access_updated',
    'profile',
    target_user_id,
    jsonb_build_object('role', target_role, 'is_active', target_is_active)
  );

  return updated_profile;
end;
$$;

alter table public.profiles enable row level security;
alter table public.audit_logs enable row level security;

revoke all on table public.profiles from anon, authenticated;
revoke all on table public.audit_logs from anon, authenticated;

grant select on table public.profiles to authenticated;
grant update (full_name, department, avatar_path) on table public.profiles to authenticated;
grant select on table public.audit_logs to authenticated;

revoke all on function public.admin_set_user_access(uuid, public.campus_role, boolean) from public;
grant execute on function public.admin_set_user_access(uuid, public.campus_role, boolean) to authenticated;
grant execute on function public.current_campus_role() to authenticated;
grant execute on function public.is_campus_admin() to authenticated;

create policy profiles_select_own_or_admin
on public.profiles
for select
to authenticated
using (id = (select auth.uid()) or public.is_campus_admin());

create policy profiles_update_own
on public.profiles
for update
to authenticated
using (id = (select auth.uid()) and is_active)
with check (id = (select auth.uid()) and is_active);

create policy audit_logs_admin_select
on public.audit_logs
for select
to authenticated
using (public.is_campus_admin());

commit;

