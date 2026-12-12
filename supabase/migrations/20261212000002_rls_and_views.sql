-- Phase 1 Migration 2: Row-Level Security Escrow & Payload-Free Flight View

-- Enable RLS on all tables
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.key_backups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.push_subscriptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;

-- 1. Profiles policies
-- Authenticated users can read profiles to discover recipients and public keys.
-- Note: approx_point only stores ~200m H3 Res 9 cell centers, never exact GPS.
CREATE POLICY "profiles_select_authenticated"
  ON public.profiles
  FOR SELECT
  TO authenticated
  USING (true);

CREATE POLICY "profiles_insert_own"
  ON public.profiles
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = id);

CREATE POLICY "profiles_update_own"
  ON public.profiles
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

-- 2. Key backups policies (strictly owner-only)
CREATE POLICY "key_backups_select_own"
  ON public.key_backups
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

CREATE POLICY "key_backups_insert_own"
  ON public.key_backups
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "key_backups_update_own"
  ON public.key_backups
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "key_backups_delete_own"
  ON public.key_backups
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id);

-- 3. Push subscriptions policies (strictly owner-only)
CREATE POLICY "push_subscriptions_select_own"
  ON public.push_subscriptions
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

CREATE POLICY "push_subscriptions_insert_own"
  ON public.push_subscriptions
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "push_subscriptions_update_own"
  ON public.push_subscriptions
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "push_subscriptions_delete_own"
  ON public.push_subscriptions
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id);

-- 4. Messages RLS Escrow Policy
-- Senders can always read their sent messages.
-- Recipients CANNOT read a message row (including ciphertext/nonce) until deliver_at <= now().
-- Direct client INSERT/UPDATE/DELETE is intentionally omitted: inserts go exclusively
-- through the send_pigeon() SECURITY DEFINER RPC so clients cannot forge deliver_at.
CREATE POLICY "messages_select_escrow"
  ON public.messages
  FOR SELECT
  TO authenticated
  USING (
    auth.uid() = sender_id
    OR (auth.uid() = recipient_id AND deliver_at <= now())
  );

-- 5. Payload-Free Public Flight Tracking View
-- Explicitly excludes ciphertext and nonce so participants can track in-flight pigeons
-- without leaking encrypted payloads before arrival.
-- Uses security_invoker = false (view owner) with an explicit auth.uid() filter so
-- recipients see incoming flights prior to deliver_at while remaining scoped to their own chats.
CREATE OR REPLACE VIEW public.flights_in_progress
WITH (security_invoker = false)
AS
SELECT
  m.id,
  m.sender_id,
  m.recipient_id,
  m.origin_point,
  m.dest_point,
  extensions.ST_Y(m.origin_point::extensions.geometry) AS origin_lat,
  extensions.ST_X(m.origin_point::extensions.geometry) AS origin_lng,
  extensions.ST_Y(m.dest_point::extensions.geometry) AS dest_lat,
  extensions.ST_X(m.dest_point::extensions.geometry) AS dest_lng,
  extensions.ST_Distance(m.origin_point, m.dest_point) AS distance_meters,
  m.sent_at,
  m.deliver_at
FROM public.messages m
WHERE auth.uid() = m.sender_id OR auth.uid() = m.recipient_id;

REVOKE ALL ON public.flights_in_progress FROM PUBLIC;
REVOKE ALL ON public.flights_in_progress FROM anon;
GRANT SELECT ON public.flights_in_progress TO authenticated;
