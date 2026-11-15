begin;

-- Delivery is optional; the in-app record remains the source of truth.
alter table public.in_app_notifications
  drop constraint if exists in_app_notifications_kind_check;
alter table public.in_app_notifications
  add constraint in_app_notifications_kind_check check (
    kind in (
      'announcement', 'community_message', 'direct_message', 'ai_review',
      'booking_reminder'
    )
  );

create unique index if not exists booking_reminder_once_idx
  on public.in_app_notifications (recipient_id, entity_id)
  where kind = 'booking_reminder';

create or replace function public.remove_cancelled_booking_reminder()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.status = 'cancelled' then
    delete from public.in_app_notifications
    where kind = 'booking_reminder' and entity_id = new.id;
  end if;
  return new;
end;
$$;
create trigger remove_cancelled_booking_reminder_after_update
after update of status on public.room_bookings
for each row when (new.status = 'cancelled')
execute function public.remove_cancelled_booking_reminder();

create table public.push_device_tokens (
  token text primary key check (length(token) between 16 and 4096),
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  platform text not null default 'android' check (platform = 'android'),
  updated_at timestamptz not null default now()
);
create index push_device_tokens_recipient_idx
  on public.push_device_tokens (recipient_id);
alter table public.push_device_tokens enable row level security;
revoke all on public.push_device_tokens from anon, authenticated;

create or replace function public.register_push_token(device_token text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.profiles
    where id = auth.uid() and is_active
  ) then
    raise exception 'An active account is required';
  end if;
  if device_token is null or length(device_token) not between 16 and 4096 then
    raise exception 'Invalid push token';
  end if;
  insert into public.push_device_tokens (token, recipient_id)
  values (device_token, auth.uid())
  on conflict (token) do update set
    recipient_id = excluded.recipient_id,
    updated_at = now();
end;
$$;

create or replace function public.unregister_push_token(device_token text)
returns void language sql security definer set search_path = '' as $$
  delete from public.push_device_tokens
  where token = device_token and recipient_id = auth.uid();
$$;
revoke all on function public.register_push_token(text) from public;
revoke all on function public.unregister_push_token(text) from public;
grant execute on function public.register_push_token(text) to authenticated;
grant execute on function public.unregister_push_token(text) to authenticated;

create table public.notification_push_queue (
  notification_id uuid primary key references public.in_app_notifications(id) on delete cascade,
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  attempts integer not null default 0,
  next_attempt_at timestamptz not null default now(),
  claimed_until timestamptz,
  delivered_at timestamptz,
  delivered_tokens text[] not null default '{}',
  last_error text,
  created_at timestamptz not null default now()
);
create index notification_push_queue_ready_idx
  on public.notification_push_queue (next_attempt_at, created_at)
  where delivered_at is null;
alter table public.notification_push_queue enable row level security;
revoke all on public.notification_push_queue from anon, authenticated;

create or replace function public.queue_notification_push()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.notification_push_queue (notification_id, recipient_id)
  values (new.id, new.recipient_id);
  return new;
end;
$$;
create trigger queue_notification_push_after_insert
after insert on public.in_app_notifications
for each row execute function public.queue_notification_push();

create or replace function public.enqueue_due_booking_reminders()
returns integer language plpgsql security definer set search_path = '' as $$
declare inserted_count integer;
begin
  if auth.role() <> 'service_role' then
    raise exception 'Service role required';
  end if;
  -- A cancelled or already started booking must never produce a late push.
  update public.notification_push_queue as queue
  set delivered_at = now(), claimed_until = null
  from public.in_app_notifications as notice
  join public.room_bookings as booking on booking.id = notice.entity_id
  where queue.notification_id = notice.id
    and notice.kind = 'booking_reminder'
    and queue.delivered_at is null
    and (booking.status <> 'confirmed' or booking.starts_at <= now());
  insert into public.in_app_notifications (
    recipient_id, kind, title, body, entity_id
  )
  select booking.user_id, 'booking_reminder', 'Booking starts soon',
    room.name || ' starts at ' ||
      to_char(booking.starts_at at time zone 'Asia/Kuala_Lumpur', 'HH12:MI AM') ||
      ' (campus time).', booking.id
  from public.room_bookings as booking
  join public.campus_rooms as room on room.id = booking.room_id
  join public.profiles as profile on profile.id = booking.user_id
  where booking.status = 'confirmed'
    and profile.is_active
    and booking.starts_at > now()
    and booking.starts_at <= now() + interval '30 minutes'
  on conflict (recipient_id, entity_id) where kind = 'booking_reminder'
    do nothing;
  get diagnostics inserted_count = row_count;
  return inserted_count;
end;
$$;

create or replace function public.claim_notification_pushes(batch_size integer default 100)
returns table (
  notification_id uuid, recipient_id uuid, kind text,
  title text, body text, entity_id uuid, conversation_id uuid,
  device_tokens text[]
) language plpgsql security definer set search_path = '' as $$
begin
  if auth.role() <> 'service_role' then
    raise exception 'Service role required';
  end if;
  return query
  with candidates as (
    select queue.notification_id
    from public.notification_push_queue as queue
    where queue.delivered_at is null
      and queue.next_attempt_at <= now()
      and (queue.claimed_until is null or queue.claimed_until < now())
      and queue.attempts < 5
    order by queue.created_at
    limit least(greatest(batch_size, 1), 100)
    for update skip locked
  ), claimed as (
    update public.notification_push_queue as queue
    set attempts = queue.attempts + 1,
        claimed_until = now() + interval '2 minutes'
    from candidates
    where queue.notification_id = candidates.notification_id
    returning queue.notification_id, queue.recipient_id, queue.delivered_tokens
  )
  select notice.id, claimed.recipient_id, notice.kind,
    notice.title, notice.body, notice.entity_id, notice.conversation_id,
    coalesce(array_agg(device.token) filter (where device.token is not null), '{}')
  from claimed
  join public.in_app_notifications as notice on notice.id = claimed.notification_id
  left join public.push_device_tokens as device
    on device.recipient_id = claimed.recipient_id
    and not (device.token = any(claimed.delivered_tokens))
  group by notice.id, claimed.recipient_id, notice.kind, notice.title,
    notice.body, notice.entity_id, notice.conversation_id;
end;
$$;

create or replace function public.complete_notification_push(
  target_notification_id uuid, delivery_error text default null,
  successful_device_tokens text[] default '{}'
) returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.role() <> 'service_role' then
    raise exception 'Service role required';
  end if;
  update public.notification_push_queue
  set delivered_at = case when delivery_error is null then now() else null end,
      delivered_tokens = array(
        select distinct unnest(
          delivered_tokens || coalesce(successful_device_tokens, '{}')
        )
      ),
      last_error = left(delivery_error, 300),
      claimed_until = null,
      next_attempt_at = case
        when delivery_error is null then next_attempt_at
        else now() + make_interval(mins => least(60, power(2, attempts)::integer))
      end
  where notification_id = target_notification_id
    and delivered_at is null;
end;
$$;

revoke all on function public.enqueue_due_booking_reminders() from public;
revoke all on function public.claim_notification_pushes(integer) from public;
revoke all on function public.complete_notification_push(uuid, text, text[]) from public;
grant execute on function public.enqueue_due_booking_reminders() to service_role;
grant execute on function public.claim_notification_pushes(integer) to service_role;
grant execute on function public.complete_notification_push(uuid, text, text[]) to service_role;

commit;
