-- Migration 10: Security Hardening, Payload Bounds, & Per-User Rate Limits

-- 1. Bound message ciphertext & nonce lengths to prevent DB/egress exhaustion
ALTER TABLE public.messages
  DROP CONSTRAINT IF EXISTS messages_ciphertext_length,
  ADD CONSTRAINT messages_ciphertext_length
    CHECK (char_length(ciphertext) BETWEEN 1 AND 16384),
  DROP CONSTRAINT IF EXISTS messages_nonce_length,
  ADD CONSTRAINT messages_nonce_length
    CHECK (char_length(nonce) BETWEEN 1 AND 64);

-- 2. Bound profiles.public_key format & length
ALTER TABLE public.profiles
  DROP CONSTRAINT IF EXISTS profiles_public_key_format,
  ADD CONSTRAINT profiles_public_key_format
    CHECK (char_length(public_key) BETWEEN 16 AND 128 AND public_key ~ '^[A-Za-z0-9+/=_-]+$');

-- 3. Validate push_subscriptions endpoints (HTTPS only) & cap per-user subscriptions
ALTER TABLE public.push_subscriptions
  DROP CONSTRAINT IF EXISTS push_subscriptions_endpoint_https,
  ADD CONSTRAINT push_subscriptions_endpoint_https
    CHECK (endpoint ~ '^https://[^[:space:]]+$' AND char_length(endpoint) <= 2048);

CREATE OR REPLACE FUNCTION public.enforce_push_subscription_limit()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_count integer;
BEGIN
  SELECT count(*)::integer
    INTO v_count
    FROM public.push_subscriptions
   WHERE user_id = NEW.user_id;

  IF v_count >= 10 THEN
    RAISE EXCEPTION 'Maximum number of push subscriptions (10) reached'
      USING ERRCODE = 'P0001';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_push_subscriptions_limit ON public.push_subscriptions;
CREATE TRIGGER trg_push_subscriptions_limit
  BEFORE INSERT ON public.push_subscriptions
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_push_subscription_limit();

-- 4. Internal rate-limit log table (only accessible by SECURITY DEFINER RPCs)
CREATE TABLE IF NOT EXISTS public.rate_limit_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  action text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_rate_limit_events_lookup
  ON public.rate_limit_events (user_id, action, created_at DESC);

ALTER TABLE public.rate_limit_events ENABLE ROW LEVEL SECURITY;
-- Intentionally no RLS policies and no client GRANTs: only SECURITY DEFINER RPCs write/read.

-- 5. Harden request_friend_by_username() with per-user lookup rate limiting
CREATE OR REPLACE FUNCTION public.request_friend_by_username(p_username text)
RETURNS TABLE (
  id uuid,
  requester_id uuid,
  addressee_id uuid,
  status text,
  created_at timestamptz,
  peer_id uuid,
  peer_username text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_me uuid;
  v_clean text;
  v_recent_attempts integer;
  v_target_id uuid;
  v_target_username text;
  v_existing public.friendships%ROWTYPE;
  v_row public.friendships%ROWTYPE;
BEGIN
  v_me := auth.uid();
  IF v_me IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  v_clean := btrim(regexp_replace(COALESCE(p_username, ''), '^@+', ''));
  IF char_length(v_clean) < 2 OR char_length(v_clean) > 32 THEN
    RAISE EXCEPTION 'Enter a valid username' USING ERRCODE = '22023';
  END IF;

  -- Mitigate username enumeration: cap friend lookup/requests to 15 per 10 minutes
  SELECT count(*)::integer
    INTO v_recent_attempts
    FROM public.rate_limit_events
   WHERE user_id = v_me
     AND action = 'friend_lookup'
     AND created_at > now() - interval '10 minutes';

  IF v_recent_attempts >= 15 THEN
    RAISE EXCEPTION 'Too many friend requests in a short time. Please wait a few minutes.'
      USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.rate_limit_events (user_id, action)
  VALUES (v_me, 'friend_lookup');

  -- Opportunistic cleanup of old events for this user
  DELETE FROM public.rate_limit_events
   WHERE user_id = v_me
     AND created_at < now() - interval '1 day';

  SELECT p.id, p.username
    INTO v_target_id, v_target_username
    FROM public.profiles p
   WHERE lower(p.username) = lower(v_clean)
   LIMIT 1;

  IF v_target_id IS NULL THEN
    RAISE EXCEPTION 'No user found with username @%', v_clean USING ERRCODE = 'P0001';
  END IF;

  IF v_target_id = v_me THEN
    RAISE EXCEPTION 'You cannot add yourself as a friend' USING ERRCODE = '22023';
  END IF;

  SELECT *
    INTO v_existing
    FROM public.friendships f
   WHERE LEAST(f.requester_id, f.addressee_id) = LEAST(v_me, v_target_id)
     AND GREATEST(f.requester_id, f.addressee_id) = GREATEST(v_me, v_target_id)
   LIMIT 1;

  IF FOUND THEN
    IF v_existing.status = 'accepted' THEN
      RAISE EXCEPTION 'You are already friends with @%', v_target_username USING ERRCODE = '23505';
    ELSIF v_existing.requester_id = v_me THEN
      RAISE EXCEPTION 'Friend request already sent to @%', v_target_username USING ERRCODE = '23505';
    ELSE
      UPDATE public.friendships
         SET status = 'accepted'
       WHERE friendships.id = v_existing.id
       RETURNING * INTO v_row;

      RETURN QUERY
      SELECT v_row.id, v_row.requester_id, v_row.addressee_id, v_row.status,
             v_row.created_at, v_target_id, v_target_username;
      RETURN;
    END IF;
  END IF;

  INSERT INTO public.friendships (requester_id, addressee_id, status)
  VALUES (v_me, v_target_id, 'pending')
  RETURNING * INTO v_row;

  RETURN QUERY
  SELECT v_row.id, v_row.requester_id, v_row.addressee_id, v_row.status,
         v_row.created_at, v_target_id, v_target_username;
END;
$$;

-- 6. Harden send_pigeon() with payload size bounds & per-user rate limits
CREATE OR REPLACE FUNCTION public.send_pigeon(
  p_recipient_id uuid,
  p_ciphertext text,
  p_nonce text
)
RETURNS TABLE (
  id uuid,
  sender_id uuid,
  recipient_id uuid,
  origin_lat double precision,
  origin_lng double precision,
  dest_lat double precision,
  dest_lng double precision,
  distance_meters double precision,
  flight_seconds double precision,
  sent_at timestamptz,
  deliver_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_sender_id uuid;
  v_origin extensions.geography(Point, 4326);
  v_dest extensions.geography(Point, 4326);
  v_distance_m double precision;
  v_base_speed_mps CONSTANT double precision := 80000.0 / 3600.0; -- ~22.222 m/s (80 km/h)
  v_min_flight_seconds CONSTANT double precision := 20.0;        -- takeoff/circle/landing floor
  v_wind_factor double precision;
  v_flight_seconds double precision;
  v_sent_at timestamptz;
  v_deliver_at timestamptz;
  v_msg_id uuid;
  v_recent_minute integer;
  v_recent_hour integer;
BEGIN
  v_sender_id := auth.uid();
  IF v_sender_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF p_ciphertext IS NULL OR char_length(p_ciphertext) = 0 THEN
    RAISE EXCEPTION 'Ciphertext must not be empty' USING ERRCODE = '22023';
  END IF;

  IF char_length(p_ciphertext) > 16384 THEN
    RAISE EXCEPTION 'PIGEON_TOO_HEAVY: Message is too heavy for a pigeon to carry'
      USING ERRCODE = '22023';
  END IF;

  IF p_nonce IS NULL OR char_length(p_nonce) = 0 OR char_length(p_nonce) > 64 THEN
    RAISE EXCEPTION 'Invalid nonce length' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.friendships f
    WHERE f.status = 'accepted'
      AND (
        (f.requester_id = v_sender_id AND f.addressee_id = p_recipient_id)
        OR (f.addressee_id = v_sender_id AND f.requester_id = p_recipient_id)
      )
  ) THEN
    RAISE EXCEPTION 'You can only send pigeons to accepted friends'
      USING ERRCODE = '42501';
  END IF;

  -- Per-sender rate limits to protect free-tier DB/egress
  SELECT count(*)::integer
    INTO v_recent_minute
    FROM public.messages
   WHERE sender_id = v_sender_id
     AND sent_at > clock_timestamp() - interval '1 minute';

  IF v_recent_minute >= 5 THEN
    RAISE EXCEPTION 'PIGEON_NEEDS_REST: Your pigeon needs a rest before flying again'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT count(*)::integer
    INTO v_recent_hour
    FROM public.messages
   WHERE sender_id = v_sender_id
     AND sent_at > clock_timestamp() - interval '1 hour';

  IF v_recent_hour >= 30 THEN
    RAISE EXCEPTION 'NO_PIGEONS_AVAILABLE: You have no pigeons available to send right now'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT approx_point
    INTO v_origin
    FROM public.profiles
   WHERE profiles.id = v_sender_id;

  IF v_origin IS NULL THEN
    RAISE EXCEPTION 'Sender location (H3 cell) must be synced before sending a pigeon'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT approx_point
    INTO v_dest
    FROM public.profiles
   WHERE profiles.id = p_recipient_id;

  IF v_dest IS NULL THEN
    RAISE EXCEPTION 'Recipient not found or has not synced their H3 location yet'
      USING ERRCODE = 'P0001';
  END IF;

  -- Geodesic distance on WGS84 spheroid
  v_distance_m := extensions.ST_Distance(v_origin, v_dest);

  -- +/- 10% random wind variance to prevent reverse-calculating exact distance from ETA
  v_wind_factor := 0.90 + (random() * 0.20);

  v_flight_seconds := GREATEST(
    v_min_flight_seconds,
    v_distance_m / (v_base_speed_mps * v_wind_factor)
  );

  v_sent_at := clock_timestamp();
  v_deliver_at := v_sent_at + make_interval(secs => v_flight_seconds);

  INSERT INTO public.messages (
    sender_id,
    recipient_id,
    ciphertext,
    nonce,
    origin_point,
    dest_point,
    sent_at,
    deliver_at
  )
  VALUES (
    v_sender_id,
    p_recipient_id,
    p_ciphertext,
    p_nonce,
    v_origin,
    v_dest,
    v_sent_at,
    v_deliver_at
  )
  RETURNING messages.id INTO v_msg_id;

  RETURN QUERY
  SELECT
    v_msg_id,
    v_sender_id,
    p_recipient_id,
    extensions.ST_Y(v_origin::extensions.geometry),
    extensions.ST_X(v_origin::extensions.geometry),
    extensions.ST_Y(v_dest::extensions.geometry),
    extensions.ST_X(v_dest::extensions.geometry),
    v_distance_m,
    v_flight_seconds,
    v_sent_at,
    v_deliver_at;
END;
$$;
