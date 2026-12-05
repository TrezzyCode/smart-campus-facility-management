-- Shared timetable visibility is separate from private attendance/roster access.
begin;

create or replace function public.list_visible_class_schedules()
returns table (
  id uuid, title text, room_id text, room_code text, room_name text,
  block text, weekday smallint, starts_at time, ends_at time,
  teacher_full_name text, created_by uuid, can_manage boolean
)
language sql stable security definer set search_path = '' as $$
  select c.id,c.title,c.room_id,r.code,r.name,r.block,c.weekday,c.starts_at,c.ends_at,
    coalesce(nullif(trim(p.full_name),''),left(p.email,5)),c.created_by,
    (c.created_by=auth.uid() or public.current_campus_role()='admin')
  from public.class_schedules c
  join public.campus_rooms r on r.id=c.room_id
  join public.profiles p on p.id=c.created_by
  where c.is_active and auth.uid() is not null and (
    public.current_campus_role() in ('staff','admin')
    or (public.current_campus_role()='student' and public.is_schedule_member(c.id))
  )
  order by c.weekday,c.starts_at,c.title,c.id;
$$;

drop policy if exists class_schedules_authenticated_select on public.class_schedules;
drop policy if exists class_schedules_enrolled_or_staff_select on public.class_schedules;
create policy class_schedules_enrolled_or_staff_select on public.class_schedules
for select to authenticated using (
  is_active and (
    public.current_campus_role() in ('staff','admin')
    or (public.current_campus_role()='student' and public.is_schedule_member(id))
  )
);
alter table public.class_schedules enable row level security;
grant select on public.class_schedules to authenticated;
revoke all on function public.list_visible_class_schedules() from public, anon;
grant execute on function public.list_visible_class_schedules() to authenticated;

-- Only invalidation events are used by Flutter; authoritative data comes from
-- the scoped RPC. Refresh/resume also recover missed delete/disconnect events.
do $$
begin
  if exists(select 1 from pg_publication where pubname='supabase_realtime') then
    if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime'
      and schemaname='public' and tablename='class_schedules') then
      alter publication supabase_realtime add table public.class_schedules;
    end if;
    if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime'
      and schemaname='public' and tablename='class_enrollments') then
      alter publication supabase_realtime add table public.class_enrollments;
    end if;
  end if;
end $$;
notify pgrst, 'reload schema';
commit;
