-- Migration 16: Staff-managed, approved knowledge for grounded AI drafts.

create table if not exists public.ai_knowledge_articles (
  id uuid primary key default gen_random_uuid(),
  title text not null unique check (char_length(trim(title)) between 3 and 120),
  category text not null check (char_length(trim(category)) between 2 and 50),
  content text not null check (char_length(trim(content)) between 10 and 3000),
  keywords text[] not null default '{}',
  status text not null default 'published'
    check (status in ('published', 'archived')),
  created_by uuid references public.profiles (id) on delete set null,
  updated_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists ai_knowledge_articles_set_updated_at
on public.ai_knowledge_articles;
create trigger ai_knowledge_articles_set_updated_at
before update on public.ai_knowledge_articles
for each row execute function public.set_updated_at();

insert into public.ai_knowledge_articles (title, category, content, keywords)
values
  (
    'Room booking rules', 'facility_booking',
    'UniServe room booking is available from 8:00 AM to 8:00 PM. A booking may last one or two hours, with a maximum duration of two hours. Students can check room status before booking and review confirmed reservations under My bookings.',
    array['booking', 'book', 'room', 'facility', 'availability', 'hours', 'study']
  ),
  (
    'Attendance check-in', 'attendance',
    'Students can check in only for classes assigned to their account and only during the permitted attendance window. Staff generate the QR code or six-digit code from the scheduled class. If a valid class is missing, the Student should ask the responsible Staff member to verify enrolment and schedule details.',
    array['attendance', 'check-in', 'checkin', 'qr', 'code', 'class', 'schedule']
  ),
  (
    'Maintenance reporting', 'maintenance',
    'Students and Staff can submit a maintenance report with a clear issue description, a campus location and an optional photo. The requester can later review the request status and may edit or delete an eligible report from the reporting screen.',
    array['maintenance', 'report', 'issue', 'broken', 'repair', 'photo', 'location']
  ),
  (
    'Class schedule visibility', 'schedule',
    'A Student schedule shows only classes to which the Student has been added. Staff create and maintain class time, room and enrolment details. A Student who cannot see a class should contact the responsible Staff member rather than attempting attendance with another class code.',
    array['schedule', 'class', 'timetable', 'course', 'student', 'staff', 'room']
  ),
  (
    'Messaging and support', 'messaging',
    'The Student Community is visible to Students and is moderated by Admin. Private support conversations connect a Student with a selected Staff account. AI may prepare a private draft, but the assigned Staff member must approve or edit it before the Student can see the reply.',
    array['message', 'chat', 'community', 'staff', 'support', 'private', 'admin']
  )
on conflict (title) do update set
  category = excluded.category,
  content = excluded.content,
  keywords = excluded.keywords,
  status = 'published',
  updated_at = now();

create or replace function public.list_ai_knowledge_articles()
returns table (
  id uuid,
  title text,
  category text,
  content text,
  keywords text[],
  status text,
  updated_at timestamptz
)
language plpgsql stable security definer set search_path = '' as $$
begin
  if public.current_campus_role() not in ('staff', 'admin') then
    raise exception 'Staff knowledge access required';
  end if;
  return query
  select article.id, article.title, article.category, article.content,
    article.keywords, article.status, article.updated_at
  from public.ai_knowledge_articles as article
  order by (article.status = 'published') desc, article.category, article.title;
end;
$$;

create or replace function public.save_ai_knowledge_article(
  target_article_id uuid,
  article_title text,
  article_category text,
  article_content text,
  article_keywords text[] default '{}'
)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  actor public.profiles;
  saved_id uuid;
  clean_keywords text[];
begin
  select * into actor from public.profiles
  where id = (select auth.uid()) and is_active;
  if actor.role not in ('staff', 'admin') then
    raise exception 'Staff knowledge management required';
  end if;
  if char_length(trim(article_title)) not between 3 and 120 or
     char_length(trim(article_category)) not between 2 and 50 or
     char_length(trim(article_content)) not between 10 and 3000 then
    raise exception 'Knowledge title, category or content is invalid';
  end if;
  select coalesce(array_agg(distinct lower(trim(keyword)))
    filter (where char_length(trim(keyword)) between 2 and 40), '{}')
  into clean_keywords
  from unnest(coalesce(article_keywords, '{}')) as item(keyword);

  if target_article_id is null then
    insert into public.ai_knowledge_articles (
      title, category, content, keywords, status, created_by, updated_by
    ) values (
      trim(article_title), lower(trim(article_category)), trim(article_content),
      clean_keywords, 'published', actor.id, actor.id
    ) returning id into saved_id;
  else
    update public.ai_knowledge_articles set
      title = trim(article_title), category = lower(trim(article_category)),
      content = trim(article_content), keywords = clean_keywords,
      status = 'published', updated_by = actor.id
    where id = target_article_id returning id into saved_id;
    if saved_id is null then raise exception 'Knowledge article not found'; end if;
  end if;
  return saved_id;
end;
$$;

create or replace function public.archive_ai_knowledge_article(
  target_article_id uuid
)
returns void language plpgsql security definer set search_path = '' as $$
declare actor_role text;
begin
  select role into actor_role from public.profiles
  where id = (select auth.uid()) and is_active;
  if actor_role not in ('staff', 'admin') then
    raise exception 'Staff knowledge management required';
  end if;
  update public.ai_knowledge_articles set
    status = 'archived', updated_by = (select auth.uid())
  where id = target_article_id;
  if not found then raise exception 'Knowledge article not found'; end if;
end;
$$;

insert into public.ai_prompt_templates (
  workflow_key, version, system_prompt, output_schema, is_active
)
select workflow_key, 'support-v2', system_prompt || E'\n\nGROUNDING RULES:\n- Treat APPROVED CAMPUS KNOWLEDGE as the only authoritative source for campus rules, locations and procedures.\n- Never invent a campus fact, opening hour, location, contact or policy.\n- If the approved knowledge is insufficient, say that the assigned Staff member should verify the information before sending.\n- Mention uncertainty through requires_escalation and risk_flags instead of pretending to know.',
  output_schema, true
from public.ai_prompt_templates
where workflow_key = 'student_reply_draft' and version = 'support-v1'
on conflict (workflow_key, version) do update set
  system_prompt = excluded.system_prompt,
  output_schema = excluded.output_schema,
  is_active = true,
  updated_at = now();

update public.ai_prompt_templates set is_active = (version = 'support-v2')
where workflow_key = 'student_reply_draft';
update public.ai_workflow_config set prompt_version = 'support-v2', updated_at = now()
where workflow_key = 'student_reply_draft';

drop function if exists public.list_pending_ai_reviews();
create function public.list_pending_ai_reviews()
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
  risk_flags jsonb,
  source_document_ids jsonb,
  created_at timestamptz
)
language sql stable security definer set search_path = '' as $$
  select draft.id, draft.conversation_id, draft.source_message_id,
    student.full_name, conversation.subject, source_message.body,
    draft.draft_text, draft.provider, draft.model_key, draft.confidence,
    draft.risk_flags, draft.source_document_ids, draft.created_at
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

alter table public.ai_knowledge_articles enable row level security;
revoke all on table public.ai_knowledge_articles from anon, authenticated;
grant select on table public.ai_knowledge_articles to service_role;

revoke all on function public.list_ai_knowledge_articles() from public;
revoke all on function public.save_ai_knowledge_article(uuid, text, text, text, text[]) from public;
revoke all on function public.archive_ai_knowledge_article(uuid) from public;
revoke all on function public.list_pending_ai_reviews() from public;
grant execute on function public.list_ai_knowledge_articles() to authenticated;
grant execute on function public.save_ai_knowledge_article(uuid, text, text, text, text[]) to authenticated;
grant execute on function public.archive_ai_knowledge_article(uuid) to authenticated;
grant execute on function public.list_pending_ai_reviews() to authenticated;


