-- Phase 1 Migration 1: Extensions & Core Schema for Loftpost
-- Enables PostGIS for geodesic distance calculations and pgcrypto for UUIDs.

CREATE SCHEMA IF NOT EXISTS extensions;

CREATE EXTENSION IF NOT EXISTS postgis WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

-- Ensure extensions schema is resolvable for geography/geometry operators
GRANT USAGE ON SCHEMA extensions TO postgres, anon, authenticated, service_role;

-- 1. User profiles (public identity + coarse H3 Resolution 9 location)
CREATE TABLE IF NOT EXISTS public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  username text UNIQUE NOT NULL
    CONSTRAINT username_length_check CHECK (char_length(username) BETWEEN 2 AND 32)
    CONSTRAINT username_format_check CHECK (username ~ '^[a-zA-Z0-9_.-]+$'),
  public_key text NOT NULL,
  h3_cell text,
  approx_point extensions.geography(Point, 4326),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_profiles_username ON public.profiles (lower(username));

-- 2. Two-layer wrapped private key backups (WebAuthn PRF + Argon2id passphrase)
CREATE TABLE IF NOT EXISTS public.key_backups (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  unlock_type text NOT NULL CHECK (unlock_type IN ('passkey_prf', 'passphrase')),
  credential_id text,
  salt text NOT NULL,
  wrapped_private_key text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT key_backups_credential_check CHECK (
    (unlock_type = 'passkey_prf' AND credential_id IS NOT NULL)
    OR (unlock_type = 'passphrase' AND credential_id IS NULL)
  )
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_key_backups_passphrase_unique
  ON public.key_backups (user_id)
  WHERE unlock_type = 'passphrase';

CREATE UNIQUE INDEX IF NOT EXISTS idx_key_backups_passkey_unique
  ON public.key_backups (user_id, credential_id)
  WHERE unlock_type = 'passkey_prf';

-- 3. Standard Web Push (VAPID) browser subscriptions
CREATE TABLE IF NOT EXISTS public.push_subscriptions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  endpoint text NOT NULL,
  p256dh text NOT NULL,
  auth_secret text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT push_subscriptions_user_endpoint_unique UNIQUE (user_id, endpoint)
);

CREATE INDEX IF NOT EXISTS idx_push_subscriptions_user_id
  ON public.push_subscriptions (user_id);

-- 4. E2EE messages held in server-side delivery escrow
CREATE TABLE IF NOT EXISTS public.messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sender_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  recipient_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  ciphertext text NOT NULL,
  nonce text NOT NULL,
  origin_point extensions.geography(Point, 4326) NOT NULL,
  dest_point extensions.geography(Point, 4326) NOT NULL,
  sent_at timestamptz NOT NULL DEFAULT now(),
  deliver_at timestamptz NOT NULL,
  notified boolean NOT NULL DEFAULT false,
  CONSTRAINT messages_deliver_after_send CHECK (deliver_at >= sent_at)
);

CREATE INDEX IF NOT EXISTS idx_messages_recipient_deliver
  ON public.messages (recipient_id, deliver_at DESC);

CREATE INDEX IF NOT EXISTS idx_messages_sender_sent
  ON public.messages (sender_id, sent_at DESC);

CREATE INDEX IF NOT EXISTS idx_messages_pending_notifications
  ON public.messages (deliver_at)
  WHERE notified = false;

-- Helper trigger to keep updated_at fresh
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_profiles_updated_at ON public.profiles;
CREATE TRIGGER trg_profiles_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS trg_key_backups_updated_at ON public.key_backups;
CREATE TRIGGER trg_key_backups_updated_at
  BEFORE UPDATE ON public.key_backups
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();
