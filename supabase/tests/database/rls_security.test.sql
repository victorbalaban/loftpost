-- pgTAP security tests for Loftpost RLS isolation & integrity:
--   1. key_backups strict owner-only access & check/unique constraints
--   2. push_subscriptions strict owner-only access
--   3. profiles anon isolation, key-substitution prevention, & username checks
--   4. trigger_pigeon_landing_pushes() escrow-aware notification claiming
--
-- Run with: supabase test db

BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;

SELECT plan(28);

-- ---------------------------------------------------------------------------
-- Seed test users & profiles (runs as postgres inside rolled-back transaction)
-- ---------------------------------------------------------------------------
INSERT INTO auth.users (id, aud, role, email, created_at, updated_at)
VALUES
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'authenticated', 'authenticated', 'alice_sec@loftpost.test', now(), now()),
  ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'authenticated', 'authenticated', 'bob_sec@loftpost.test',   now(), now()),
  ('cccccccc-cccc-cccc-cccc-cccccccccccc', 'authenticated', 'authenticated', 'charlie_sec@loftpost.test', now(), now());

INSERT INTO public.profiles (id, username, public_key, h3_cell, approx_point)
VALUES
  (
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
    'alice_sec',
    'pk_alice_authentic',
    '8928308280fffff',
    extensions.ST_SetSRID(extensions.ST_MakePoint(-122.4194, 37.7749), 4326)::extensions.geography
  ),
  (
    'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
    'bob_sec',
    'pk_bob_authentic',
    '89283082877ffff',
    extensions.ST_SetSRID(extensions.ST_MakePoint(-122.4000, 37.7900), 4326)::extensions.geography
  );

INSERT INTO public.key_backups (user_id, unlock_type, credential_id, salt, wrapped_private_key)
VALUES
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'passphrase', NULL, 'salt_pass_1', 'wrapped_key_pass_1'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'passkey_prf', 'cred_1', 'salt_prf_1', 'wrapped_key_prf_1');

INSERT INTO public.push_subscriptions (user_id, endpoint, p256dh, auth_secret)
VALUES
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'https://push.example/alice-1', 'p256dh_secret', 'auth_secret_val');

INSERT INTO public.friendships (requester_id, addressee_id, status)
VALUES
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'accepted');

-- ---------------------------------------------------------------------------
-- 1. key_backups strict owner-only isolation & constraints
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', true);

SELECT is(
  (SELECT count(*)::integer FROM public.key_backups),
  2,
  'Owner (Alice) can read her own key_backups'
);

-- Act as Bob
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', true);

SELECT is_empty(
  $$SELECT id, wrapped_private_key, salt FROM public.key_backups$$,
  'Other authenticated user (Bob) cannot read Alice key_backups'
);

SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '{}', true);
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT is_empty(
  $$SELECT id FROM public.key_backups$$,
  'anon cannot read key_backups'
);

-- Bob attempts to spoof INSERT for Alice
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', true);

SELECT throws_ok(
  $$
    INSERT INTO public.key_backups (user_id, unlock_type, credential_id, salt, wrapped_private_key)
    VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid, 'passphrase', NULL, 'evil', 'evil')
  $$,
  '42501',
  NULL,
  'User cannot INSERT key_backup for another user_id'
);

-- Bob attempts to tamper with or delete Alice key_backups
UPDATE public.key_backups
SET wrapped_private_key = 'tampered';

DELETE FROM public.key_backups;

RESET ROLE;
SELECT is(
  (
    SELECT count(*)::integer
    FROM public.key_backups
    WHERE user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid
      AND wrapped_private_key IN ('wrapped_key_pass_1', 'wrapped_key_prf_1')
  ),
  2,
  'Bob UPDATE on key_backups does not modify Alice wrapped_private_key'
);

SELECT is(
  (
    SELECT count(*)::integer
    FROM public.key_backups
    WHERE user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid
  ),
  2,
  'Bob DELETE on key_backups does not delete Alice backups'
);

-- Check & unique constraints on key_backups (as Alice)
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', true);

SELECT throws_ok(
  $$
    INSERT INTO public.key_backups (user_id, unlock_type, credential_id, salt, wrapped_private_key)
    VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid, 'passkey_prf', NULL, 's', 'w')
  $$,
  '23514',
  NULL,
  'passkey_prf backup without credential_id is rejected by check constraint'
);

SELECT throws_ok(
  $$
    INSERT INTO public.key_backups (user_id, unlock_type, credential_id, salt, wrapped_private_key)
    VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid, 'passphrase', 'unexpected_cred', 's', 'w')
  $$,
  '23514',
  NULL,
  'passphrase backup with non-null credential_id is rejected by check constraint'
);

SELECT throws_ok(
  $$
    INSERT INTO public.key_backups (user_id, unlock_type, credential_id, salt, wrapped_private_key)
    VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid, 'passphrase', NULL, 's2', 'w2')
  $$,
  '23505',
  NULL,
  'Duplicate passphrase backup for same user is rejected by unique index'
);

-- ---------------------------------------------------------------------------
-- 2. push_subscriptions strict owner-only isolation
-- ---------------------------------------------------------------------------
SELECT is(
  (SELECT count(*)::integer FROM public.push_subscriptions),
  1,
  'Owner (Alice) can read her own push_subscriptions'
);

-- Act as Bob
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', true);

SELECT is_empty(
  $$SELECT id, endpoint, p256dh, auth_secret FROM public.push_subscriptions$$,
  'Other authenticated user (Bob) cannot read Alice push_subscriptions'
);

SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '{}', true);
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT is_empty(
  $$SELECT id FROM public.push_subscriptions$$,
  'anon cannot read push_subscriptions'
);

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', true);

SELECT throws_ok(
  $$
    INSERT INTO public.push_subscriptions (user_id, endpoint, p256dh, auth_secret)
    VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid, 'https://evil.test/push', 'p', 'a')
  $$,
  '42501',
  NULL,
  'User cannot INSERT push_subscription for another user_id'
);

UPDATE public.push_subscriptions
SET endpoint = 'https://evil.test/hijacked';

DELETE FROM public.push_subscriptions;

RESET ROLE;
SELECT is(
  (
    SELECT endpoint
    FROM public.push_subscriptions
    WHERE user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid
  ),
  'https://push.example/alice-1',
  'Bob UPDATE on push_subscriptions does not hijack Alice endpoint'
);

SELECT is(
  (
    SELECT count(*)::integer
    FROM public.push_subscriptions
    WHERE user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid
  ),
  1,
  'Bob DELETE on push_subscriptions does not delete Alice subscription'
);

-- ---------------------------------------------------------------------------
-- 3. profiles anon isolation, key-substitution prevention, & username checks
-- ---------------------------------------------------------------------------
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '{}', true);
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT is_empty(
  $$SELECT id FROM public.profiles$$,
  'anon cannot read profiles'
);

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', true);

SELECT is(
  (SELECT count(*)::integer FROM public.profiles WHERE id IN (
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid,
    'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'::uuid
  )),
  2,
  'authenticated user can discover accepted friend profiles and public keys'
);

-- Bob (or Charlie) cannot INSERT a profile with another user's id
SELECT throws_ok(
  $$
    INSERT INTO public.profiles (id, username, public_key)
    VALUES ('cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid, 'charlie_spoof', 'pk_evil')
  $$,
  '42501',
  NULL,
  'User cannot INSERT profile for a different auth.uid()'
);

-- Bob cannot overwrite Alice public_key (prevents key-substitution MITM)
UPDATE public.profiles
SET public_key = 'pk_evil_mitm'
WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid;

RESET ROLE;
SELECT is(
  (
    SELECT public_key
    FROM public.profiles
    WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid
  ),
  'pk_alice_authentic',
  'Other user cannot overwrite Alice public_key'
);

-- Username length & format checks (as Charlie)
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"cccccccc-cccc-cccc-cccc-cccccccccccc","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', 'cccccccc-cccc-cccc-cccc-cccccccccccc', true);

SELECT throws_ok(
  $$
    INSERT INTO public.profiles (id, username, public_key)
    VALUES ('cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid, 'a', 'pk_c')
  $$,
  '23514',
  NULL,
  'Username shorter than 2 characters is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.profiles (id, username, public_key)
    VALUES ('cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid, 'bad<script>', 'pk_c')
  $$,
  '23514',
  NULL,
  'Username with disallowed characters is rejected'
);

-- Case-insensitive duplicate username is rejected
SELECT throws_ok(
  $$
    INSERT INTO public.profiles (id, username, public_key)
    VALUES ('cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid, 'ALICE_SEC', 'pk_c')
  $$,
  '23505',
  NULL,
  'Case-insensitive duplicate username is rejected'
);

-- Valid profile insert for Charlie; Charlie cannot read non-friend Alice/Bob profiles
INSERT INTO public.profiles (id, username, public_key)
VALUES ('cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid, 'charlie_sec', 'pk_c');

SELECT is_empty(
  $$SELECT id FROM public.profiles WHERE id <> 'cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid$$,
  'Non-friend cannot read other users profiles'
);

-- Charlie requests friendship with Alice by mixed-case @username
SELECT is(
  (SELECT peer_username FROM public.request_friend_by_username('@ALICE_SEC')),
  'alice_sec',
  'request_friend_by_username() resolves @username case-insensitively'
);

-- Alice sees the pending request and accepts it
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', true);

SELECT is(
  (SELECT count(*)::integer FROM public.list_friendships() WHERE peer_username = 'charlie_sec' AND status = 'pending'),
  1,
  'Alice sees pending friend request from Charlie'
);

SELECT lives_ok(
  $$
    SELECT public.accept_friend_request(
      (SELECT id FROM public.list_friendships() WHERE peer_username = 'charlie_sec' AND status = 'pending' LIMIT 1)
    )
  $$,
  'Alice can accept pending friend request from Charlie'
);

-- ---------------------------------------------------------------------------
-- 4. send_pigeon() notified=false & trigger_pigeon_landing_pushes() claiming
-- ---------------------------------------------------------------------------
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', true);

-- Send two pigeons from Alice to Bob
SELECT id AS due_id
  FROM public.send_pigeon('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'::uuid, 'ct_due', 'nc_due')
\gset

SELECT id AS inflight_id
  FROM public.send_pigeon('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'::uuid, 'ct_fly', 'nc_fly')
\gset

RESET ROLE;
SELECT is(
  (SELECT count(*)::integer FROM public.messages WHERE id IN (:'due_id'::uuid, :'inflight_id'::uuid) AND notified = false),
  2,
  'send_pigeon() initializes notified = false for new messages'
);

-- Fast-forward only due_id past deliver_at; leave inflight_id in the future
UPDATE public.messages
SET sent_at = now() - interval '25 seconds',
    deliver_at = now() - interval '1 second'
WHERE id = :'due_id'::uuid;

SELECT public.trigger_pigeon_landing_pushes();

SELECT ok(
  (SELECT notified = true  FROM public.messages WHERE id = :'due_id'::uuid)
  AND
  (SELECT notified = false FROM public.messages WHERE id = :'inflight_id'::uuid),
  'trigger_pigeon_landing_pushes() marks only due messages notified=true and leaves in-flight messages false'
);

SELECT * FROM finish();
ROLLBACK;
