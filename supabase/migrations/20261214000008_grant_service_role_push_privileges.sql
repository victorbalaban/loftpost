-- Grant table privileges needed by the `send-push` Edge Function (`service_role`).
-- Hosted Supabase projects do not automatically grant table privileges on
-- tables created via CLI migrations.

GRANT SELECT, DELETE ON public.push_subscriptions TO service_role;
GRANT SELECT, UPDATE ON public.messages TO service_role;
