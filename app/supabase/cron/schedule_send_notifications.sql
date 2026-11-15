-- Run once in Supabase SQL Editor after saving PUSH_CRON_SECRET in Edge Function
-- Secrets and the same value in Vault as uniserve_push_cron_secret.
-- Never paste a secret into this file.

create extension if not exists pg_cron with schema pg_catalog;
grant usage on schema cron to postgres;
grant all privileges on all tables in schema cron to postgres;
create extension if not exists pg_net with schema extensions;

select cron.schedule(
  'uniserve-send-notifications',
  '* * * * *',
  $$
  select net.http_post(
    url := 'https://YOUR_PROJECT_REF.supabase.co/functions/v1/send-notifications',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', (
        select decrypted_secret from vault.decrypted_secrets
        where name = 'uniserve_push_cron_secret'
      )
    ),
    body := '{}'::jsonb
  );
  $$
);
