-- Migration 9: Server-side chat_read_cursors + Friend Request Web Push Notifications

-- 1. Per-user, per-peer read cursor table (survives PWA reinstalls & syncs across devices)
CREATE TABLE IF NOT EXISTS public.chat_read_cursors (
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  peer_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  last_read_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, peer_id),
  CONSTRAINT chat_read_cursors_no_self CHECK (user_id <> peer_id)
);

CREATE INDEX IF NOT EXISTS idx_chat_read_cursors_user_id
  ON public.chat_read_cursors (user_id);

DROP TRIGGER IF EXISTS trg_chat_read_cursors_updated_at ON public.chat_read_cursors;
CREATE TRIGGER trg_chat_read_cursors_updated_at
  BEFORE UPDATE ON public.chat_read_cursors
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.chat_read_cursors ENABLE ROW LEVEL SECURITY;

CREATE POLICY "chat_read_cursors_select_own"
  ON public.chat_read_cursors
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

CREATE POLICY "chat_read_cursors_insert_own"
  ON public.chat_read_cursors
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "chat_read_cursors_update_own"
  ON public.chat_read_cursors
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "chat_read_cursors_delete_own"
  ON public.chat_read_cursors
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id);

GRANT SELECT, INSERT, UPDATE, DELETE ON public.chat_read_cursors TO authenticated;

-- Seed cursors for already-landed historical messages so existing users do not
-- see their entire past history marked as unread on upgrade.
INSERT INTO public.chat_read_cursors (user_id, peer_id, last_read_at)
SELECT recipient_id, sender_id, max(deliver_at)
FROM public.messages
WHERE deliver_at <= now()
  AND recipient_id <> sender_id
GROUP BY recipient_id, sender_id
ON CONFLICT (user_id, peer_id) DO NOTHING;

-- 2. Track whether a pending friend request has triggered a Web Push notification
ALTER TABLE public.friendships
  ADD COLUMN IF NOT EXISTS notified boolean NOT NULL DEFAULT false;

-- Backfill existing rows as already notified so deploying doesn't spam old requests.
UPDATE public.friendships
SET notified = true
WHERE notified = false;

CREATE INDEX IF NOT EXISTS idx_friendships_pending_notifications
  ON public.friendships (created_at)
  WHERE status = 'pending' AND notified = false;

-- 3. Extend trigger_pigeon_landing_pushes() to claim both landed messages and pending friend requests
CREATE OR REPLACE FUNCTION public.trigger_pigeon_landing_pushes()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_pigeon_recipient_ids uuid[];
  v_friend_recipient_ids uuid[];
  v_project_url text;
  v_cron_secret text;
BEGIN
  -- Atomically claim all due, un-notified messages so overlapping runs never double-notify.
  WITH due_messages AS (
    SELECT id, recipient_id
    FROM public.messages
    WHERE deliver_at <= now()
      AND notified = false
    FOR UPDATE SKIP LOCKED
  ),
  marked_messages AS (
    UPDATE public.messages m
    SET notified = true
    FROM due_messages
    WHERE m.id = due_messages.id
    RETURNING due_messages.recipient_id
  )
  SELECT ARRAY(SELECT DISTINCT recipient_id FROM marked_messages)
    INTO v_pigeon_recipient_ids;

  -- Atomically claim all pending, un-notified friend requests.
  WITH due_friends AS (
    SELECT id, addressee_id
    FROM public.friendships
    WHERE status = 'pending'
      AND notified = false
    FOR UPDATE SKIP LOCKED
  ),
  marked_friends AS (
    UPDATE public.friendships f
    SET notified = true
    FROM due_friends
    WHERE f.id = due_friends.id
    RETURNING due_friends.addressee_id
  )
  SELECT ARRAY(SELECT DISTINCT addressee_id FROM marked_friends)
    INTO v_friend_recipient_ids;

  IF COALESCE(array_length(v_pigeon_recipient_ids, 1), 0) = 0
     AND COALESCE(array_length(v_friend_recipient_ids, 1), 0) = 0 THEN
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
      'recipient_ids', COALESCE(to_jsonb(v_pigeon_recipient_ids), '[]'::jsonb),
      'friend_request_recipient_ids', COALESCE(to_jsonb(v_friend_recipient_ids), '[]'::jsonb)
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.trigger_pigeon_landing_pushes() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.trigger_pigeon_landing_pushes() FROM anon;
REVOKE ALL ON FUNCTION public.trigger_pigeon_landing_pushes() FROM authenticated;
