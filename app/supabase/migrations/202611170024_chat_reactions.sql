begin;

create table public.chat_reactions (
  id uuid primary key default gen_random_uuid(),
  community_message_id uuid references public.community_messages(id) on delete cascade,
  direct_message_id uuid references public.direct_messages(id) on delete cascade,
  conversation_id uuid references public.direct_conversations(id) on delete cascade,
  scope text generated always as (
    case when direct_message_id is null then 'community' else 'direct' end
  ) stored,
  user_id uuid not null references public.profiles(id) on delete cascade,
  emoji text not null check (emoji in ('👍', '❤️', '😂', '😮', '😢', '🙏')),
  created_at timestamptz not null default now(),
  constraint chat_reactions_target_check check (
    (community_message_id is not null and direct_message_id is null and conversation_id is null)
    or (community_message_id is null and direct_message_id is not null and conversation_id is not null)
  )
);

create unique index chat_reactions_community_user_idx
  on public.chat_reactions (community_message_id, user_id)
  where community_message_id is not null;
create unique index chat_reactions_direct_user_idx
  on public.chat_reactions (direct_message_id, user_id)
  where direct_message_id is not null;
create index chat_reactions_conversation_idx
  on public.chat_reactions (conversation_id);

alter table public.chat_reactions enable row level security;
revoke all on public.chat_reactions from public, anon, authenticated;
grant select on public.chat_reactions to authenticated;

create policy chat_reactions_visible_select on public.chat_reactions
  for select to authenticated using (
    (community_message_id is not null
      and public.current_campus_role() in ('student', 'admin')
      and exists (select 1 from public.community_messages m where m.id = community_message_id))
    or (direct_message_id is not null
      and exists (
        select 1 from public.direct_messages m
        join public.direct_conversations c on c.id = m.conversation_id
        where m.id = direct_message_id and c.id = chat_reactions.conversation_id
          and (c.student_id = (select auth.uid()) or c.staff_id = (select auth.uid()))
      ))
  );

create or replace function public.toggle_chat_reaction(
  target_message_id uuid, target_direct boolean, reaction_emoji text
) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  caller_id uuid := (select auth.uid());
  target_conversation_id uuid;
  existing_reaction public.chat_reactions;
begin
  if caller_id is null or reaction_emoji not in ('👍', '❤️', '😂', '😮', '😢', '🙏')
      or reaction_emoji is null then
    raise exception 'Invalid reaction';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtext(caller_id::text),
    pg_catalog.hashtext(target_message_id::text)
  );
  if target_direct then
    select m.conversation_id into target_conversation_id
    from public.direct_messages m
    join public.direct_conversations c on c.id = m.conversation_id
    where m.id = target_message_id and c.status = 'open'
      and (c.student_id = caller_id or c.staff_id = caller_id)
      and public.current_campus_role() in ('student', 'staff');
    if target_conversation_id is null then
      raise exception 'Message not found or conversation closed';
    end if;
    select * into existing_reaction from public.chat_reactions
    where direct_message_id = target_message_id and user_id = caller_id for update;
  else
    if public.current_campus_role() not in ('student', 'admin')
        or not exists (select 1 from public.community_messages where id = target_message_id) then
      raise exception 'Message not found or not authorized';
    end if;
    select * into existing_reaction from public.chat_reactions
    where community_message_id = target_message_id and user_id = caller_id for update;
  end if;

  if existing_reaction.id is not null then
    if existing_reaction.emoji = reaction_emoji then
      delete from public.chat_reactions where id = existing_reaction.id;
    else
      update public.chat_reactions set emoji = reaction_emoji where id = existing_reaction.id;
    end if;
  elsif target_direct then
    insert into public.chat_reactions (direct_message_id, conversation_id, user_id, emoji)
    values (target_message_id, target_conversation_id, caller_id, reaction_emoji);
  else
    insert into public.chat_reactions (community_message_id, user_id, emoji)
    values (target_message_id, caller_id, reaction_emoji);
  end if;
end;
$$;

revoke all on function public.toggle_chat_reaction(uuid, boolean, text) from public;
grant execute on function public.toggle_chat_reaction(uuid, boolean, text) to authenticated;

alter table public.chat_reactions replica identity full;
do $$ begin
  if not exists (select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'chat_reactions') then
    alter publication supabase_realtime add table public.chat_reactions;
  end if;
end $$;

commit;
