begin;

-- The existing SELECT policy is intentionally broader for Staff. Cancellation
-- is owner-only for every role and never grants direct table UPDATE/DELETE.
create or replace function public.get_my_room_booking_history()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare caller uuid := auth.uid(); instant timestamptz := statement_timestamp();
begin
  if caller is null or public.current_campus_role() is null then
    raise exception 'Active campus account required';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
    'id', b.id, 'starts_at', b.starts_at, 'ends_at', b.ends_at,
    'status', b.status, 'can_cancel', b.status = 'confirmed' and b.starts_at > instant,
    'campus_rooms', jsonb_build_object('block', r.block, 'code', r.code, 'name', r.name)
  ) order by b.starts_at desc, b.id)
  from public.room_bookings b join public.campus_rooms r on r.id = b.room_id
  where b.user_id = caller), '[]'::jsonb);
end;
$$;

create or replace function public.cancel_room_booking(target_booking_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare caller uuid := auth.uid(); item public.room_bookings; target_room text;
begin
  if caller is null or public.current_campus_role() is null then
    raise exception 'Active campus account required';
  end if;
  select room_id into target_room from public.room_bookings
  where id = target_booking_id and user_id = caller;
  if not found then raise exception 'Booking not found or not owned by you'; end if;
  -- Same lock and order as both create_room_booking entry points. A waiting
  -- creation sees the released slot only after the cancellation commits.
  perform pg_advisory_xact_lock(hashtextextended(target_room, 0));
  select * into item from public.room_bookings
  where id = target_booking_id and user_id = caller for update;
  if not found then raise exception 'Booking not found or not owned by you'; end if;
  if item.status = 'cancelled' then return; end if; -- Safe retry after lost response.
  -- Read wall time AFTER waiting for locks; a transaction started earlier must
  -- not cancel a class-time booking after its actual start.
  if item.starts_at <= clock_timestamp() then
    raise exception 'Only bookings that have not started can be cancelled';
  end if;
  update public.room_bookings set status = 'cancelled' where id = item.id;
  -- Migration020's status trigger deletes the reminder and cascades the queue.
end;
$$;

-- Serialize each reminder insert with cancellation. The previous INSERT/SELECT
-- could read a pre-cancellation snapshot and recreate a deleted reminder later.
create or replace function public.enqueue_due_booking_reminders()
returns integer language plpgsql security definer set search_path = '' as $$
declare item record; inserted_count integer := 0; affected integer;
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'Service role required';
  end if;
  update public.notification_push_queue q set delivered_at = now(), claimed_until = null
  from public.in_app_notifications n join public.room_bookings b on b.id = n.entity_id
  where q.notification_id = n.id and n.kind = 'booking_reminder'
    and q.delivered_at is null and (b.status <> 'confirmed' or b.starts_at <= clock_timestamp());
  for item in
    select b.id, b.user_id, b.starts_at, r.name
    from public.room_bookings b join public.campus_rooms r on r.id = b.room_id
    join public.profiles p on p.id = b.user_id
    where b.status = 'confirmed' and p.is_active
      and b.starts_at > clock_timestamp()
      and b.starts_at <= clock_timestamp() + interval '30 minutes'
    order by b.id for update of b skip locked
  loop
    if item.starts_at <= clock_timestamp() then continue; end if;
    insert into public.in_app_notifications(recipient_id, kind, title, body, entity_id)
    values(item.user_id, 'booking_reminder', 'Booking starts soon',
      item.name || ' starts at ' || to_char(item.starts_at at time zone 'Asia/Kuala_Lumpur',
      'HH12:MI AM') || ' (campus time).', item.id)
    on conflict (recipient_id, entity_id) where kind = 'booking_reminder' do nothing;
    get diagnostics affected = row_count;
    inserted_count := inserted_count + affected;
  end loop;
  return inserted_count;
end;
$$;

delete from public.in_app_notifications n using public.room_bookings b
where n.kind = 'booking_reminder' and n.entity_id = b.id and b.status = 'cancelled';

revoke all on function public.get_my_room_booking_history() from public, anon;
revoke all on function public.cancel_room_booking(uuid) from public, anon;
revoke all on function public.enqueue_due_booking_reminders() from public, anon, authenticated;
grant execute on function public.get_my_room_booking_history(), public.cancel_room_booking(uuid) to authenticated;
grant execute on function public.enqueue_due_booking_reminders() to service_role;

commit;
