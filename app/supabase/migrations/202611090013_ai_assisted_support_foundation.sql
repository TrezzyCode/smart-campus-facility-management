begin;

-- Conversation lifecycle: retain history while keeping one active case per pair.
alter table public.direct_conversations
  add column if not exists subject text not null default 'Campus support',
  add column if not exists category text not null default 'general',
  add column if not exists status text not null default 'open',
  add column if not exists opened_at timestamptz not null default now(),
  add column if not exists resolved_at timestamptz,
  add column if not exists last_message_at timestamptz,
  add column if not exists context_version integer not null default 1;

alter table public.direct_conversations
  drop constraint if exists direct_conversations_student_id_staff_id_key;
alter table public.direct_conversations
  drop constraint if exists direct_conversations_status_check;
alter table public.direct_conversations
  add constraint direct_conversations_status_check
  check (status in ('open', 'resolved', 'archived'));

create unique index if not exists direct_conversations_one_open_pair_idx
on public.direct_conversations (student_id, staff_id)
where status = 'open';
create index if not exists direct_conversations_participant_activity_idx
on public.direct_conversations (student_id, staff_id, last_message_at desc);

create table if not exists public.conversation_summaries (
  conversation_id uuid primary key references public.direct_conversations (id) on delete cascade,
  summary text not null default '',
  confirmed_facts jsonb not null default '[]'::jsonb,
  unresolved_items jsonb not null default '[]'::jsonb,
  last_message_id uuid references public.direct_messages (id) on delete set null,
  message_count integer not null default 0,
  updated_at timestamptz not null default now()
);

create table if not exists public.ai_model_registry (
  id uuid primary key default gen_random_uuid(),
  provider text not null,
  model_key text not null,
  display_name text not null,
  is_free_tier boolean not null default false,
  is_enabled boolean not null default false,
  configuration jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (provider, model_key)
);

create table if not exists public.ai_workflow_config (
  workflow_key text primary key,
  model_id uuid not null references public.ai_model_registry (id),
  prompt_version text not null default 'v1',
  temperature numeric(3,2) not null default 0.20,
  max_output_tokens integer not null default 500,
  is_enabled boolean not null default false,
  fallback_workflow text not null default 'manual_staff_reply',
  updated_at timestamptz not null default now(),
  check (temperature between 0 and 2),
  check (max_output_tokens between 64 and 4096)
);

create table if not exists public.ai_jobs (
  id uuid primary key default gen_random_uuid(),
  workflow_key text not null default 'student_reply_draft',
  conversation_id uuid not null references public.direct_conversations (id) on delete cascade,
  source_message_id uuid not null unique references public.direct_messages (id) on delete cascade,
  requested_by uuid not null references public.profiles (id) on delete cascade,
  assigned_staff_id uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'queued',
  input_payload jsonb not null default '{}'::jsonb,
  error_code text,
  error_message text,
  attempts integer not null default 0,
  created_at timestamptz not null default now(),
  started_at timestamptz,
  completed_at timestamptz,
  check (status in (
    'queued', 'generating', 'pending_review', 'approved',
    'edited_and_sent', 'rejected', 'failed', 'expired'
  ))
);

create table if not exists public.ai_reply_drafts (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null unique references public.ai_jobs (id) on delete cascade,
  conversation_id uuid not null references public.direct_conversations (id) on delete cascade,
  source_message_id uuid not null references public.direct_messages (id) on delete cascade,
  assigned_staff_id uuid not null references public.profiles (id) on delete cascade,
  draft_text text not null check (char_length(trim(draft_text)) between 1 and 4000),
  provider text not null,
  model_key text not null,
  prompt_version text not null default 'v1',
  confidence numeric(4,3),
  risk_flags jsonb not null default '[]'::jsonb,
  source_document_ids jsonb not null default '[]'::jsonb,
  status text not null default 'pending_review',
  reviewed_by uuid references public.profiles (id) on delete set null,
  reviewed_at timestamptz,
  final_text text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (confidence is null or confidence between 0 and 1),
  check (status in ('pending_review', 'approved', 'edited_and_sent', 'rejected', 'expired'))
);

create index if not exists ai_reply_drafts_staff_status_idx
on public.ai_reply_drafts (assigned_staff_id, status, created_at desc);

create table if not exists public.ai_review_feedback (
  id uuid primary key default gen_random_uuid(),
  draft_id uuid not null references public.ai_reply_drafts (id) on delete cascade,
  reviewer_id uuid not null references public.profiles (id) on delete cascade,
  action text not null,
  original_text text not null,
  final_text text,
  reviewer_note text,
  created_at timestamptz not null default now(),
  check (action in ('approved', 'edited_and_sent', 'rejected'))
);

create table if not exists public.ai_audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid references public.profiles (id) on delete set null,
  conversation_id uuid references public.direct_conversations (id) on delete set null,
  draft_id uuid references public.ai_reply_drafts (id) on delete set null,
  event_type text not null,
  event_data jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

insert into public.ai_model_registry (
  provider, model_key, display_name, is_free_tier, is_enabled
) values ('mock', 'mock-support-v1', 'Mock campus support model', true, true)
on conflict (provider, model_key) do update
set display_name = excluded.display_name, is_enabled = true;

insert into public.ai_workflow_config (
  workflow_key, model_id, prompt_version, is_enabled
)
select 'student_reply_draft', id, 'mock-v1', true
from public.ai_model_registry
where provider = 'mock' and model_key = 'mock-support-v1'
on conflict (workflow_key) do update
set model_id = excluded.model_id,
    prompt_version = excluded.prompt_version,
    is_enabled = excluded.is_enabled,
    updated_at = now();

create or replace function public.touch_direct_conversation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  update public.direct_conversations
  set last_message_at = new.created_at
  where id = new.conversation_id;
  return new;
end;
$$;

drop trigger if exists direct_message_touch_conversation on public.direct_messages;
create trigger direct_message_touch_conversation
after insert on public.direct_messages
for each row execute function public.touch_direct_conversation();

create or replace function public.get_or_create_direct_conversation(target_user_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  caller_id uuid := (select auth.uid());
  caller_role public.campus_role := public.current_campus_role();
  target_role public.campus_role;
  result_id uuid;
  selected_student_id uuid;
  selected_staff_id uuid;
begin
  select role into target_role from public.profiles
  where id = target_user_id and is_active;
  if caller_role = 'student' and target_role = 'staff' then
    selected_student_id := caller_id; selected_staff_id := target_user_id;
  elsif caller_role = 'staff' and target_role = 'student' then
    selected_student_id := target_user_id; selected_staff_id := caller_id;
  else
    raise exception 'Private messages are only available between students and staff';
  end if;
  select id into result_id from public.direct_conversations
  where student_id = selected_student_id and staff_id = selected_staff_id
    and status = 'open'
  order by opened_at desc limit 1;
  if result_id is null then
    insert into public.direct_conversations (student_id, staff_id)
    values (selected_student_id, selected_staff_id)
    returning id into result_id;
  end if;
  return result_id;
end;
$$;

create or replace function public.start_new_direct_conversation(
  target_user_id uuid,
  conversation_subject text default 'Campus support'
)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  caller_id uuid := (select auth.uid());
  caller_role public.campus_role := public.current_campus_role();
  target_role public.campus_role;
  selected_student_id uuid;
  selected_staff_id uuid;
  result_id uuid;
begin
  select role into target_role from public.profiles
  where id = target_user_id and is_active;
  if caller_role = 'student' and target_role = 'staff' then
    selected_student_id := caller_id; selected_staff_id := target_user_id;
  elsif caller_role = 'staff' and target_role = 'student' then
    selected_student_id := target_user_id; selected_staff_id := caller_id;
  else
    raise exception 'Private messages are only available between students and staff';
  end if;
  update public.ai_reply_drafts set status = 'expired', updated_at = now()
  where conversation_id in (
    select id from public.direct_conversations
    where student_id = selected_student_id and staff_id = selected_staff_id
      and status = 'open'
  ) and status = 'pending_review';
  update public.ai_jobs set status = 'expired', completed_at = now()
  where conversation_id in (
    select id from public.direct_conversations
    where student_id = selected_student_id and staff_id = selected_staff_id
      and status = 'open'
  ) and status = 'pending_review';
  update public.direct_conversations
  set status = 'resolved', resolved_at = now()
  where student_id = selected_student_id and staff_id = selected_staff_id
    and status = 'open';
  insert into public.direct_conversations (student_id, staff_id, subject)
  values (
    selected_student_id, selected_staff_id,
    left(coalesce(nullif(trim(conversation_subject), ''), 'Campus support'), 120)
  ) returning id into result_id;
  return result_id;
end;
$$;

create or replace function public.resolve_direct_conversation(target_conversation_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.ai_reply_drafts set status = 'expired', updated_at = now()
  where conversation_id = target_conversation_id and status = 'pending_review'
    and exists (
      select 1 from public.direct_conversations
      where id = target_conversation_id
        and (student_id = (select auth.uid()) or staff_id = (select auth.uid()))
    );
  update public.ai_jobs set status = 'expired', completed_at = now()
  where conversation_id = target_conversation_id and status = 'pending_review'
    and exists (
      select 1 from public.direct_conversations
      where id = target_conversation_id
        and (student_id = (select auth.uid()) or staff_id = (select auth.uid()))
    );
  update public.direct_conversations
  set status = 'resolved', resolved_at = now()
  where id = target_conversation_id and status = 'open'
    and (student_id = (select auth.uid()) or staff_id = (select auth.uid()));
  if not found then raise exception 'Conversation not found or not authorized'; end if;
end;
$$;

-- Phase-one mock generator. Replaced by an Edge Function in the next phase.
create or replace function public.create_mock_ai_review()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  conversation public.direct_conversations;
  sender_role public.campus_role;
  created_job public.ai_jobs;
  created_draft public.ai_reply_drafts;
  preview text;
begin
  select role into sender_role from public.profiles where id = new.sender_id;
  if sender_role <> 'student' or new.attachment_path is not null then return new; end if;
  select * into conversation from public.direct_conversations
  where id = new.conversation_id and status = 'open';
  if conversation.id is null then return new; end if;
  preview := left(regexp_replace(trim(new.body), '[\r\n]+', ' ', 'g'), 240);
  insert into public.ai_jobs (
    conversation_id, source_message_id, requested_by, assigned_staff_id,
    status, input_payload, attempts, started_at, completed_at
  ) values (
    conversation.id, new.id, new.sender_id, conversation.staff_id,
    'pending_review', jsonb_build_object('student_message', preview), 1, now(), now()
  ) returning * into created_job;
  insert into public.ai_reply_drafts (
    job_id, conversation_id, source_message_id, assigned_staff_id,
    draft_text, provider, model_key, prompt_version, confidence
  ) values (
    created_job.id, conversation.id, new.id, conversation.staff_id,
    'Thank you for contacting UniServe about “' || preview || '”. '
      || 'I have reviewed your message and will help you with the next step.',
    'mock', 'mock-support-v1', 'mock-v1', 0.500
  ) returning * into created_draft;
  insert into public.in_app_notifications (
    recipient_id, kind, title, body, entity_id, conversation_id
  ) values (
    conversation.staff_id, 'ai_review', 'AI reply needs review',
    left(new.sender_name || ': ' || preview, 180), created_draft.id,
    conversation.id
  );
  return new;
end;
$$;

drop trigger if exists direct_message_mock_ai_review on public.direct_messages;
create trigger direct_message_mock_ai_review
after insert on public.direct_messages
for each row execute function public.create_mock_ai_review();

alter table public.in_app_notifications
  drop constraint if exists in_app_notifications_kind_check;
alter table public.in_app_notifications
  add constraint in_app_notifications_kind_check check (
    kind in ('announcement', 'community_message', 'direct_message', 'ai_review')
  );

create or replace function public.list_pending_ai_reviews()
returns table (
  id uuid,
  conversation_id uuid,
  source_message_id uuid,
  student_name text,
  subject text,
  student_message text,
  draft_text text,
  provider text,
  model_key text,
  confidence numeric,
  created_at timestamptz
)
language sql stable security definer set search_path = '' as $$
  select draft.id, draft.conversation_id, draft.source_message_id,
    student.full_name, conversation.subject, source_message.body,
    draft.draft_text, draft.provider, draft.model_key, draft.confidence,
    draft.created_at
  from public.ai_reply_drafts as draft
  join public.direct_conversations as conversation
    on conversation.id = draft.conversation_id
  join public.profiles as student on student.id = conversation.student_id
  join public.direct_messages as source_message
    on source_message.id = draft.source_message_id
  where draft.status = 'pending_review'
    and (
      draft.assigned_staff_id = (select auth.uid()) or
      public.current_campus_role() = 'admin'
    )
  order by draft.created_at;
$$;

create or replace function public.review_ai_draft(
  target_draft_id uuid,
  review_action text,
  reviewed_text text default null,
  review_note text default null
)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  draft public.ai_reply_drafts;
  reviewer public.profiles;
  final_body text;
  created_message_id uuid;
  final_status text;
begin
  select * into draft from public.ai_reply_drafts
  where id = target_draft_id for update;
  if draft.id is null or draft.status <> 'pending_review' then
    raise exception 'AI draft is no longer awaiting review';
  end if;
  select * into reviewer from public.profiles
  where id = (select auth.uid()) and is_active;
  if reviewer.role not in ('staff', 'admin') or
     (reviewer.role = 'staff' and reviewer.id <> draft.assigned_staff_id) then
    raise exception 'Staff review access required';
  end if;
  if review_action not in ('approve', 'edit_and_send', 'reject') then
    raise exception 'Invalid AI review action';
  end if;
  if review_action = 'reject' then
    final_status := 'rejected';
  else
    final_body := case when review_action = 'approve' then draft.draft_text
      else trim(reviewed_text) end;
    if char_length(coalesce(final_body, '')) not between 1 and 2000 then
      raise exception 'Reviewed reply must be between 1 and 2000 characters';
    end if;
    final_status := case when review_action = 'approve'
      then 'approved' else 'edited_and_sent' end;
    insert into public.direct_messages (
      conversation_id, sender_id, sender_name, body
    ) values (
      draft.conversation_id, reviewer.id, reviewer.full_name, final_body
    ) returning id into created_message_id;
  end if;
  update public.ai_reply_drafts set
    status = final_status, reviewed_by = reviewer.id, reviewed_at = now(),
    final_text = final_body, updated_at = now()
  where id = draft.id;
  update public.ai_jobs set status = final_status, completed_at = now()
  where id = draft.job_id;
  insert into public.ai_review_feedback (
    draft_id, reviewer_id, action, original_text, final_text, reviewer_note
  ) values (
    draft.id, reviewer.id, final_status, draft.draft_text, final_body,
    nullif(trim(review_note), '')
  );
  insert into public.ai_audit_logs (
    actor_id, conversation_id, draft_id, event_type, event_data
  ) values (
    reviewer.id, draft.conversation_id, draft.id, final_status,
    jsonb_build_object('message_id', created_message_id)
  );
  update public.in_app_notifications set is_read = true
  where recipient_id = reviewer.id and kind = 'ai_review'
    and entity_id = draft.id;
  return created_message_id;
end;
$$;

alter table public.conversation_summaries enable row level security;
alter table public.ai_model_registry enable row level security;
alter table public.ai_workflow_config enable row level security;
alter table public.ai_jobs enable row level security;
alter table public.ai_reply_drafts enable row level security;
alter table public.ai_review_feedback enable row level security;
alter table public.ai_audit_logs enable row level security;

revoke all on table public.conversation_summaries, public.ai_model_registry,
  public.ai_workflow_config, public.ai_jobs, public.ai_reply_drafts,
  public.ai_review_feedback, public.ai_audit_logs from anon, authenticated;
grant select on table public.ai_reply_drafts to authenticated;

create policy ai_reply_drafts_staff_select on public.ai_reply_drafts
for select to authenticated using (
  assigned_staff_id = (select auth.uid()) or
  public.current_campus_role() = 'admin'
);

alter table public.ai_reply_drafts replica identity full;
do $$ begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'ai_reply_drafts'
  ) then alter publication supabase_realtime add table public.ai_reply_drafts; end if;
end $$;

revoke all on function public.start_new_direct_conversation(uuid, text) from public;
revoke all on function public.resolve_direct_conversation(uuid) from public;
revoke all on function public.list_pending_ai_reviews() from public;
revoke all on function public.review_ai_draft(uuid, text, text, text) from public;
grant execute on function public.start_new_direct_conversation(uuid, text) to authenticated;
grant execute on function public.resolve_direct_conversation(uuid) to authenticated;
grant execute on function public.list_pending_ai_reviews() to authenticated;
grant execute on function public.review_ai_draft(uuid, text, text, text) to authenticated;

commit;

