-- Migration 17: move the AI draft workflow to the current free Flash-Lite model.
-- Keep the previous model registered so rollback remains possible.

insert into public.ai_model_registry (
  provider, model_key, display_name, is_free_tier, is_enabled
) values (
  'google', 'gemini-3.5-flash-lite', 'Gemini 3.5 Flash-Lite', true, true
)
on conflict (provider, model_key) do update set
  display_name = excluded.display_name,
  is_free_tier = true,
  is_enabled = true,
  updated_at = now();

update public.ai_workflow_config
set model_id = (
      select id from public.ai_model_registry
      where provider = 'google' and model_key = 'gemini-3.5-flash-lite'
    ),
    updated_at = now()
where workflow_key = 'student_reply_draft';


