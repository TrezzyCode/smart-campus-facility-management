begin;

-- Only the active report owner may edit/remove a submitted report. Locking the
-- row serializes these actions with facilities status changes.
create or replace function public.update_maintenance_request(
  target_request_id uuid, request_location text, request_description text,
  request_photo_path text default null
) returns void language plpgsql security definer set search_path = '' as $$
declare item public.maintenance_requests; caller uuid := auth.uid();
begin
  if caller is null or public.current_campus_role() is null then
    raise exception 'Active campus account required';
  end if;
  if request_location is null or length(trim(request_location)) not between 2 and 160
    or request_description is null or length(trim(request_description)) not between 3 and 1200 then
    raise exception 'Enter a location (2-160 characters) and description (3-1200 characters)';
  end if;
  select * into item from public.maintenance_requests
  where id = target_request_id and student_id = caller for update;
  if not found then raise exception 'Report not found or not owned by you'; end if;
  if item.status <> 'submitted' then
    raise exception 'This report is already being handled and cannot be edited or deleted';
  end if;
  -- Keep existing attachments unless a valid owner-scoped path is supplied.
  if request_photo_path is not null and request_photo_path is distinct from item.photo_path
    and split_part(request_photo_path, '/', 1) <> caller::text then
    raise exception 'Photo must belong to your account';
  end if;
  update public.maintenance_requests set location = trim(request_location),
    description = trim(request_description), photo_path = coalesce(nullif(trim(request_photo_path), ''), item.photo_path)
  where id = item.id;
end;
$$;

create or replace function public.delete_maintenance_request(target_request_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare item public.maintenance_requests;
begin
  if auth.uid() is null or public.current_campus_role() is null then
    raise exception 'Active campus account required';
  end if;
  select * into item from public.maintenance_requests
  where id = target_request_id and student_id = auth.uid() for update;
  if not found then raise exception 'Report not found or not owned by you'; end if;
  if item.status <> 'submitted' then
    raise exception 'This report is already being handled and cannot be edited or deleted';
  end if;
  delete from public.maintenance_requests where id = item.id;
end;
$$;

revoke all on function public.update_maintenance_request(uuid,text,text,text) from public, anon;
revoke all on function public.delete_maintenance_request(uuid) from public, anon;
grant execute on function public.update_maintenance_request(uuid,text,text,text),
  public.delete_maintenance_request(uuid) to authenticated;

create or replace function public.update_maintenance_request_status(target_request_id uuid, next_status text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or public.current_campus_role() is null
    or public.current_campus_role() not in ('staff','admin') then
    raise exception 'Staff access required';
  end if;
  if next_status is null or next_status not in ('submitted','assigned','progress','resolved') then
    raise exception 'Invalid maintenance status';
  end if;
  update public.maintenance_requests set status = next_status where id = target_request_id;
  if not found then raise exception 'Maintenance request not found'; end if;
end;
$$;
revoke all on function public.update_maintenance_request_status(uuid,text) from public, anon;
grant execute on function public.update_maintenance_request_status(uuid,text) to authenticated;

commit;
