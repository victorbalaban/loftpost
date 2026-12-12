-- Phase 1 Migration 5: Explicit Table Privileges for `authenticated` Role
-- Hosted Supabase projects do not automatically grant table privileges on
-- tables created via CLI migrations; RLS policies still enforce row-level access.

GRANT SELECT, INSERT, UPDATE ON public.profiles TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.key_backups TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.push_subscriptions TO authenticated;
GRANT SELECT ON public.messages TO authenticated;
