begin;

create or replace function public.create_room_booking_local(
  target_room_id text,
  booking_date date,
  start_time time,
  end_time time
)
returns public.room_bookings
language plpgsql
security definer
set search_path = ''
as $$
declare
  requested_start timestamptz;
  requested_end timestamptz;
  created_booking public.room_bookings;
begin
  if (select auth.uid()) is null then
    raise exception 'Authentication required';
  end if;
  if public.current_campus_role() is null then
    raise exception 'Account is inactive or not authorized';
  end if;
  if start_time < time '08:00' or end_time > time '20:00' then
    raise exception 'Booking is outside campus opening hours';
  end if;
  if end_time <= start_time or end_time - start_time > interval '2 hours' then
    raise exception 'A booking may not exceed two hours';
  end if;

  -- The app sends campus wall-clock values as date + HH:mm. Construct the
  -- timestamp here so a phone or browser timezone cannot shift the booking.
  requested_start := (booking_date + start_time)
    at time zone 'Asia/Kuala_Lumpur';
  requested_end := (booking_date + end_time)
    at time zone 'Asia/Kuala_Lumpur';

  if requested_start <= now() then
    raise exception 'Booking must start in the future';
  end if;
  if not exists (
    select 1 from public.campus_rooms
    where id = target_room_id and is_active
  ) then
    raise exception 'Room not found';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(target_room_id, 0));
  if exists (
    select 1 from public.room_bookings
    where room_id = target_room_id
      and status = 'confirmed'
      and starts_at < requested_end
      and ends_at > requested_start
  ) then
    raise exception 'Room is already booked for this time';
  end if;

  insert into public.room_bookings (room_id, user_id, starts_at, ends_at)
  values (
    target_room_id,
    (select auth.uid()),
    requested_start,
    requested_end
  ) returning * into created_booking;
  return created_booking;
end;
$$;

revoke all on function public.create_room_booking_local(text, date, time, time)
from public;
grant execute on function public.create_room_booking_local(text, date, time, time)
to authenticated;

commit;

