-- Phase 1 Migration 3: Server-Side Flight Physics & Delivery Escrow RPC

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

REVOKE ALL ON FUNCTION public.send_pigeon(uuid, text, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.send_pigeon(uuid, text, text) FROM anon;
GRANT EXECUTE ON FUNCTION public.send_pigeon(uuid, text, text) TO authenticated;
