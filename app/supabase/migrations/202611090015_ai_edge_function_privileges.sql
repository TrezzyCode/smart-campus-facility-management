-- Migration 15: explicit least-privilege access for the AI Edge Function.
-- The hosted Supabase secret key assumes the service_role database role.

grant usage on schema public to service_role;

grant select on table
  public.profiles,
  public.direct_conversations,
  public.direct_messages,
  public.conversation_summaries,
  public.ai_workflow_config,
  public.ai_model_registry,
  public.ai_prompt_templates,
  public.ai_reply_drafts
to service_role;

grant update on table
  public.ai_jobs,
  public.ai_reply_drafts
to service_role;

grant insert on table
  public.ai_audit_logs
to service_role;


