-- Phase 4 Migration 4: pg_cron + pg_net Web Push Notification Dispatch
--
-- Setup note (set once via Supabase SQL Editor / Vault; never commit secrets):
--   SELECT vault.create_secret('https://<project-ref>.supabase.co', 'loftpost_project_url');
--   SELECT vault.create_secret('<random-shared-secret>', 'loftpost_cron_secret');
--   -- And set CRON_SHARED_SECRET=<same-secret> in Edge Function secrets.

CREATE EXTENSION IF NOT EXISTS pg_cron WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA extensions;

CREATE OR REPLACE FUNCTION public.trigger_pigeon_landing_pushes()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_recipient_ids uuid[];
  v_project_url text;
  v_cron_secret text;
BEGIN
  -- Atomically claim all due, un-notified messages so overlapping runs never double-notify.
  WITH due AS (
    SELECT id, recipient_id
    FROM public.messages
    WHERE deliver_at <= now()
      AND notified = false
    FOR UPDATE SKIP LOCKED
  ),
  marked AS (
    UPDATE public.messages m
    SET notified = true
    FROM due
    WHERE m.id = due.id
    RETURNING due.recipient_id
  )
  SELECT ARRAY(SELECT DISTINCT recipient_id FROM marked)
    INTO v_recipient_ids;

  IF COALESCE(array_length(v_recipient_ids, 1), 0) = 0 THEN
    RETURN;
  END IF;

  IF to_regclass('vault.decrypted_secrets') IS NULL THEN
    RAISE NOTICE 'Supabase Vault not available; skipping Edge Function HTTP dispatch.';
    RETURN;
  END IF;

  SELECT decrypted_secret
    INTO v_project_url
    FROM vault.decrypted_secrets
   WHERE name = 'loftpost_project_url'
   LIMIT 1;

  SELECT decrypted_secret
    INTO v_cron_secret
    FROM vault.decrypted_secrets
   WHERE name = 'loftpost_cron_secret'
   LIMIT 1;

  IF v_project_url IS NULL OR v_cron_secret IS NULL THEN
    RAISE NOTICE 'loftpost_project_url or loftpost_cron_secret not set in Vault; skipping send-push HTTP call.';
    RETURN;
  END IF;

  PERFORM net.http_post(
    url := rtrim(v_project_url, '/') || '/functions/v1/send-push',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', v_cron_secret
    ),
    body := jsonb_build_object(
      'recipient_ids', v_recipient_ids
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.trigger_pigeon_landing_pushes() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.trigger_pigeon_landing_pushes() FROM anon;
REVOKE ALL ON FUNCTION public.trigger_pigeon_landing_pushes() FROM authenticated;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM cron.job WHERE jobname = 'loftpost-pigeon-landing-push'
  ) THEN
    PERFORM cron.unschedule('loftpost-pigeon-landing-push');
  END IF;
END;
$$;

SELECT cron.schedule(
  'loftpost-pigeon-landing-push',
  '* * * * *',
  $$SELECT public.trigger_pigeon_landing_pushes();$$
);
