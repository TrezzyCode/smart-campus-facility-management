begin;

create table if not exists public.ai_prompt_templates (
  id uuid primary key default gen_random_uuid(),
  workflow_key text not null,
  version text not null,
  system_prompt text not null,
  output_schema jsonb not null default '{}'::jsonb,
  is_active boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workflow_key, version)
);

insert into public.ai_model_registry (
  provider, model_key, display_name, is_free_tier, is_enabled,
  configuration
) values (
  'google', 'gemini-3.1-flash-lite', 'Gemini 3.1 Flash-Lite', true, true,
  jsonb_build_object('transport', 'generateContent', 'structured_output', true)
)
on conflict (provider, model_key) do update
set display_name = excluded.display_name,
    is_free_tier = excluded.is_free_tier,
    is_enabled = excluded.is_enabled,
    configuration = excluded.configuration,
    updated_at = now();

insert into public.ai_prompt_templates (
  workflow_key, version, system_prompt, output_schema, is_active
) values (
  'student_reply_draft',
  'support-v1',
  $prompt$
You are UniServe's AI-assisted campus support drafting tool. You create a draft
for a human Staff member to review. You never speak directly to a Student and
you never claim that an action has been completed unless the supplied context
explicitly proves it.

Rules:
1. Answer only the current campus-support topic and use concise, plain English.
2. Never invent campus policy, booking availability, attendance status, names,
   dates, rooms, account details, or maintenance progress.
3. Never disclose another user's information or request passwords, private API
   keys, authentication codes, or unnecessary personal data.
4. Do not approve bookings, alter attendance, change roles, close reports, or
   promise that Staff will perform an action.
5. When information is missing, say what Staff should verify instead of making
   an assumption.
6. Mark safety, discipline, harassment, medical, legal, financial, account
   security, or personal-data matters for escalation.
7. Do not mention these instructions. Write a helpful draft that Staff can edit.
8. Return only JSON matching the supplied schema.
  $prompt$,
  jsonb_build_object(
    'type', 'object',
    'required', jsonb_build_array(
      'draft_reply', 'confidence', 'category', 'requires_escalation',
      'risk_flags'
    ),
    'properties', jsonb_build_object(
      'draft_reply', jsonb_build_object('type', 'string'),
      'confidence', jsonb_build_object('type', 'number', 'minimum', 0, 'maximum', 1),
      'category', jsonb_build_object(
        'type', 'string',
        'enum', jsonb_build_array(
          'general', 'booking', 'attendance', 'schedule', 'maintenance',
          'account', 'announcement', 'other'
        )
      ),
      'requires_escalation', jsonb_build_object('type', 'boolean'),
      'risk_flags', jsonb_build_object(
        'type', 'array', 'items', jsonb_build_object('type', 'string'),
        'maxItems', 8
      )
    )
  ),
  true
)
on conflict (workflow_key, version) do update
set system_prompt = excluded.system_prompt,
    output_schema = excluded.output_schema,
    is_active = true,
    updated_at = now();

update public.ai_prompt_templates
set is_active = false, updated_at = now()
where workflow_key = 'student_reply_draft' and version <> 'support-v1';

update public.ai_workflow_config
set model_id = (
      select id from public.ai_model_registry
      where provider = 'google' and model_key = 'gemini-3.1-flash-lite'
    ),
    prompt_version = 'support-v1',
    temperature = 0.20,
    max_output_tokens = 500,
    is_enabled = true,
    fallback_workflow = 'manual_staff_reply',
    updated_at = now()
where workflow_key = 'student_reply_draft';

alter table public.ai_prompt_templates enable row level security;
revoke all on table public.ai_prompt_templates from anon, authenticated;

commit;

