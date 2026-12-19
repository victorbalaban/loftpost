-- Migration 12: Qualify rate_limit_events table alias in request_friend_by_username()
-- Fixes SQLSTATE 42702 (column reference "created_at" is ambiguous with RETURNS TABLE output param).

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
    FROM public.rate_limit_events rle
   WHERE rle.user_id = v_me
     AND rle.action = 'friend_lookup'
     AND rle.created_at > now() - interval '10 minutes';

  IF v_recent_attempts >= 15 THEN
    RAISE EXCEPTION 'Too many friend requests in a short time. Please wait a few minutes.'
      USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.rate_limit_events (user_id, action)
  VALUES (v_me, 'friend_lookup');

  -- Opportunistic cleanup of old events for this user
  DELETE FROM public.rate_limit_events rle
   WHERE rle.user_id = v_me
     AND rle.created_at < now() - interval '1 day';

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
      UPDATE public.friendships f
         SET status = 'accepted'
       WHERE f.id = v_existing.id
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
