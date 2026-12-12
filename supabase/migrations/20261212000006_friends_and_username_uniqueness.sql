-- Phase 2 Migration 6: Case-Insensitive Unique Usernames, Mutual Friendships, & Friends-Only Visibility

-- 1. Enforce case-insensitive uniqueness on usernames (same as email)
DROP INDEX IF EXISTS public.idx_profiles_username;
CREATE UNIQUE INDEX IF NOT EXISTS idx_profiles_username_lower_unique
  ON public.profiles (lower(username));

-- 2. Mutual friendships & pending friend requests
CREATE TABLE IF NOT EXISTS public.friendships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  requester_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  addressee_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT friendships_no_self CHECK (requester_id <> addressee_id)
);

-- Prevent duplicate or inverse-direction rows between the same two users
CREATE UNIQUE INDEX IF NOT EXISTS idx_friendships_unique_pair
  ON public.friendships (
    LEAST(requester_id, addressee_id),
    GREATEST(requester_id, addressee_id)
  );

CREATE INDEX IF NOT EXISTS idx_friendships_addressee_status
  ON public.friendships (addressee_id, status);

CREATE INDEX IF NOT EXISTS idx_friendships_requester_status
  ON public.friendships (requester_id, status);

DROP TRIGGER IF EXISTS trg_friendships_updated_at ON public.friendships;
CREATE TRIGGER trg_friendships_updated_at
  BEFORE UPDATE ON public.friendships
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.friendships ENABLE ROW LEVEL SECURITY;

-- Participants can view their own pending/accepted friendships
CREATE POLICY "friendships_select_participant"
  ON public.friendships
  FOR SELECT
  TO authenticated
  USING (auth.uid() = requester_id OR auth.uid() = addressee_id);

-- Requester can insert a pending request (also handled via request_friend_by_username RPC)
CREATE POLICY "friendships_insert_requester"
  ON public.friendships
  FOR INSERT
  TO authenticated
  WITH CHECK (
    auth.uid() = requester_id
    AND status = 'pending'
    AND requester_id <> addressee_id
  );

-- Either participant can decline, cancel, or unfriend via DELETE
CREATE POLICY "friendships_delete_participant"
  ON public.friendships
  FOR DELETE
  TO authenticated
  USING (auth.uid() = requester_id OR auth.uid() = addressee_id);

-- Explicit table grants (no direct UPDATE; state transitions go through accept_friend_request)
GRANT SELECT, INSERT, DELETE ON public.friendships TO authenticated;

-- 3. Restrict profiles visibility to self and accepted friends only
DROP POLICY IF EXISTS "profiles_select_authenticated" ON public.profiles;
CREATE POLICY "profiles_select_friends_and_self"
  ON public.profiles
  FOR SELECT
  TO authenticated
  USING (
    auth.uid() = id
    OR EXISTS (
      SELECT 1
      FROM public.friendships f
      WHERE f.status = 'accepted'
        AND (
          (f.requester_id = auth.uid() AND f.addressee_id = profiles.id)
          OR (f.addressee_id = auth.uid() AND f.requester_id = profiles.id)
        )
    )
  );

-- 4. RPC: Send a friend request by exact @username (case-insensitive)
-- Returns the created/updated friendship row with peer_username so the caller
-- never needs broad SELECT access to public.profiles.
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
  IF char_length(v_clean) < 2 THEN
    RAISE EXCEPTION 'Enter a valid username' USING ERRCODE = '22023';
  END IF;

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
      -- The other user already requested us: auto-accept!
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

REVOKE ALL ON FUNCTION public.request_friend_by_username(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.request_friend_by_username(text) FROM anon;
GRANT EXECUTE ON FUNCTION public.request_friend_by_username(text) TO authenticated;

-- 5. RPC: Accept a pending incoming friend request
CREATE OR REPLACE FUNCTION public.accept_friend_request(p_friendship_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_me uuid;
  v_updated integer;
BEGIN
  v_me := auth.uid();
  IF v_me IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  UPDATE public.friendships
     SET status = 'accepted'
   WHERE id = p_friendship_id
     AND addressee_id = v_me
     AND status = 'pending';

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated = 0 THEN
    RAISE EXCEPTION 'Pending friend request not found' USING ERRCODE = 'P0001';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.accept_friend_request(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.accept_friend_request(uuid) FROM anon;
GRANT EXECUTE ON FUNCTION public.accept_friend_request(uuid) TO authenticated;

-- 6. RPC: List all friendships (pending + accepted) with peer username only
-- Allows showing @username on pending requests without exposing location or keys.
CREATE OR REPLACE FUNCTION public.list_friendships()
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
STABLE
SET search_path = public
AS $$
DECLARE
  v_me uuid;
BEGIN
  v_me := auth.uid();
  IF v_me IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    f.id,
    f.requester_id,
    f.addressee_id,
    f.status,
    f.created_at,
    p.id AS peer_id,
    p.username AS peer_username
  FROM public.friendships f
  JOIN public.profiles p
    ON p.id = CASE
      WHEN f.requester_id = v_me THEN f.addressee_id
      ELSE f.requester_id
    END
  WHERE f.requester_id = v_me OR f.addressee_id = v_me
  ORDER BY f.created_at DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.list_friendships() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.list_friendships() FROM anon;
GRANT EXECUTE ON FUNCTION public.list_friendships() TO authenticated;

-- 7. Require accepted friendship in send_pigeon()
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
BEGIN
  v_sender_id := auth.uid();
  IF v_sender_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF p_ciphertext IS NULL OR char_length(p_ciphertext) = 0 THEN
    RAISE EXCEPTION 'Ciphertext must not be empty' USING ERRCODE = '22023';
  END IF;

  IF p_nonce IS NULL OR char_length(p_nonce) = 0 THEN
    RAISE EXCEPTION 'Nonce must not be empty' USING ERRCODE = '22023';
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
