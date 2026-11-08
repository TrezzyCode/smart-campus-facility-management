begin;

-- Query availability from campus wall-clock values. This mirrors
-- create_room_booking_local so device timezones cannot shift the window.
create or replace function public.get_room_availability_local(
  booking_date date,
  start_time time,
  end_time time
)
returns table (room_id text, is_booked boolean)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  requested_start timestamptz;
  requested_end timestamptz;
begin
  if (select auth.uid()) is null then
    raise exception 'Authentication required';
  end if;
  if end_time <= start_time then
    raise exception 'End time must be later than start time';
  end if;

  requested_start := (booking_date + start_time)
    at time zone 'Asia/Kuala_Lumpur';
  requested_end := (booking_date + end_time)
    at time zone 'Asia/Kuala_Lumpur';

  return query
  select
    room.id,
    exists (
      select 1
      from public.room_bookings as booking
      where booking.room_id = room.id
        and booking.status = 'confirmed'
        and booking.starts_at < requested_end
        and booking.ends_at > requested_start
    )
  from public.campus_rooms as room
  where room.is_active
  order by room.code;
end;
$$;

-- Return every confirmed interval for a campus calendar date. The client uses
-- this to explain why a room can be available now but booked at another time.
create or replace function public.get_room_booking_windows_local(
  booking_date date
)
returns table (room_id text, starts_at time, ends_at time)
language sql
stable
security definer
set search_path = ''
as $$
  select
    booking.room_id,
    (booking.starts_at at time zone 'Asia/Kuala_Lumpur')::time,
    (booking.ends_at at time zone 'Asia/Kuala_Lumpur')::time
  from public.room_bookings as booking
  where booking.status = 'confirmed'
    and (booking.starts_at at time zone 'Asia/Kuala_Lumpur')::date = booking_date
  order by booking.starts_at;
$$;

revoke all on function public.get_room_availability_local(date, time, time)
from public;
revoke all on function public.get_room_booking_windows_local(date)
from public;
grant execute on function public.get_room_availability_local(date, time, time)
to authenticated;
grant execute on function public.get_room_booking_windows_local(date)
to authenticated;

commit;

