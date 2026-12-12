-- pgTAP tests for Loftpost RLS Delivery Escrow, Payload-Free Flight View,
-- and send_pigeon() SECURITY DEFINER RPC.
--
-- Run with: supabase test db

BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;

SELECT plan(27);

-- ---------------------------------------------------------------------------
-- 1. Schema & view payload-isolation checks
-- ---------------------------------------------------------------------------
SELECT hasnt_column(
  'public',
  'flights_in_progress',
  'ciphertext',
  'flights_in_progress view must not expose ciphertext'
);

SELECT hasnt_column(
  'public',
  'flights_in_progress',
  'nonce',
  'flights_in_progress view must not expose nonce'
);

-- ---------------------------------------------------------------------------
-- Seed test users & profiles (runs as postgres inside rolled-back transaction)
-- ---------------------------------------------------------------------------
INSERT INTO auth.users (id, aud, role, email, created_at, updated_at)
VALUES
  ('11111111-1111-1111-1111-111111111111', 'authenticated', 'authenticated', 'alice@loftpost.test', now(), now()),
  ('22222222-2222-2222-2222-222222222222', 'authenticated', 'authenticated', 'bob@loftpost.test',   now(), now()),
  ('33333333-3333-3333-3333-333333333333', 'authenticated', 'authenticated', 'eve@loftpost.test',   now(), now()),
  ('44444444-4444-4444-4444-444444444444', 'authenticated', 'authenticated', 'noloc@loftpost.test', now(), now());

INSERT INTO public.profiles (id, username, public_key, h3_cell, approx_point)
VALUES
  (
    '11111111-1111-1111-1111-111111111111',
    'alice',
    'pk_alice_test',
    '8928308280fffff',
    extensions.ST_SetSRID(extensions.ST_MakePoint(-122.4194, 37.7749), 4326)::extensions.geography
  ),
  (
    '22222222-2222-2222-2222-222222222222',
    'bob',
    'pk_bob_test',
    '89283082877ffff',
    extensions.ST_SetSRID(extensions.ST_MakePoint(-122.4000, 37.7900), 4326)::extensions.geography
  ),
  (
    '33333333-3333-3333-3333-333333333333',
    'eve',
    'pk_eve_test',
    '8928308283bffff',
    extensions.ST_SetSRID(extensions.ST_MakePoint(-122.4500, 37.7600), 4326)::extensions.geography
  ),
  (
    '44444444-4444-4444-4444-444444444444',
    'noloc',
    'pk_noloc_test',
    NULL,
    NULL
  );

INSERT INTO public.friendships (requester_id, addressee_id, status)
VALUES
  ('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222', 'accepted'),
  ('11111111-1111-1111-1111-111111111111', '44444444-4444-4444-4444-444444444444', 'accepted'),
  ('44444444-4444-4444-4444-444444444444', '22222222-2222-2222-2222-222222222222', 'accepted');

-- ---------------------------------------------------------------------------
-- 2. send_pigeon() RPC authorization & validation
-- ---------------------------------------------------------------------------
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '{}', true);
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT throws_ok(
  $$SELECT * FROM public.send_pigeon('22222222-2222-2222-2222-222222222222'::uuid, 'ct', 'nc')$$,
  '42501',
  NULL,
  'anon cannot execute send_pigeon()'
);

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{}', true);
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT throws_ok(
  $$SELECT * FROM public.send_pigeon('22222222-2222-2222-2222-222222222222'::uuid, 'ct', 'nc')$$,
  '42501',
  'Authentication required',
  'authenticated role without auth.uid() is rejected by send_pigeon()'
);

-- Act as Alice
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);

SELECT throws_ok(
  $$SELECT * FROM public.send_pigeon('22222222-2222-2222-2222-222222222222'::uuid, '', 'nonce_ok')$$,
  '22023',
  'Ciphertext must not be empty',
  'send_pigeon() rejects empty ciphertext'
);

SELECT throws_ok(
  $$SELECT * FROM public.send_pigeon('22222222-2222-2222-2222-222222222222'::uuid, 'ct_ok', '')$$,
  '22023',
  'Nonce must not be empty',
  'send_pigeon() rejects empty nonce'
);

SELECT throws_ok(
  $$SELECT * FROM public.send_pigeon('33333333-3333-3333-3333-333333333333'::uuid, 'ct_ok', 'nonce_ok')$$,
  '42501',
  'You can only send pigeons to accepted friends',
  'send_pigeon() rejects non-friend recipient'
);

SELECT throws_ok(
  $$SELECT * FROM public.send_pigeon('44444444-4444-4444-4444-444444444444'::uuid, 'ct_ok', 'nonce_ok')$$,
  'P0001',
  'Recipient not found or has not synced their H3 location yet',
  'send_pigeon() rejects recipient without synced approx_point'
);

-- Act as noloc (no approx_point)
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"44444444-4444-4444-4444-444444444444","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', '44444444-4444-4444-4444-444444444444', true);

SELECT throws_ok(
  $$SELECT * FROM public.send_pigeon('22222222-2222-2222-2222-222222222222'::uuid, 'ct_ok', 'nonce_ok')$$,
  'P0001',
  'Sender location (H3 cell) must be synced before sending a pigeon',
  'send_pigeon() rejects sender without synced approx_point'
);

-- Act as Alice and send a real pigeon to Bob
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);

SELECT ok(
  (
    SELECT (deliver_at >= sent_at + interval '20 seconds')
       AND (sender_id = '11111111-1111-1111-1111-111111111111'::uuid)
       AND (recipient_id = '22222222-2222-2222-2222-222222222222'::uuid)
    FROM public.send_pigeon(
      '22222222-2222-2222-2222-222222222222'::uuid,
      'sealed_ciphertext_v1',
      'sealed_nonce_v1'
    )
  ),
  'send_pigeon() enforces >= 20s flight floor and binds sender_id to auth.uid()'
);

-- ---------------------------------------------------------------------------
-- 3. Pre-delivery RLS escrow on public.messages (deliver_at > now())
-- ---------------------------------------------------------------------------
-- Alice (sender) CAN read her sent message immediately
SELECT is(
  (
    SELECT ciphertext
    FROM public.messages
    WHERE sender_id = '11111111-1111-1111-1111-111111111111'::uuid
      AND recipient_id = '22222222-2222-2222-2222-222222222222'::uuid
  ),
  'sealed_ciphertext_v1',
  'Sender can read own sent message before deliver_at'
);

-- Bob (recipient) CANNOT read message before deliver_at
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);

SELECT is_empty(
  $$SELECT id, ciphertext, nonce FROM public.messages$$,
  'Recipient cannot read message row (ciphertext/nonce) before deliver_at'
);

-- Eve (unrelated user) CANNOT read message before deliver_at
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);

SELECT is_empty(
  $$SELECT id FROM public.messages$$,
  'Unrelated authenticated user cannot read message before deliver_at'
);

-- anon CANNOT read message before deliver_at
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '{}', true);
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT is_empty(
  $$SELECT id FROM public.messages$$,
  'anon cannot read message before deliver_at'
);

-- ---------------------------------------------------------------------------
-- 4. Payload-free public.flights_in_progress view pre-delivery
-- ---------------------------------------------------------------------------
-- Alice (sender) sees flight
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);

SELECT is(
  (SELECT count(*)::integer FROM public.flights_in_progress),
  1,
  'Sender can track in-flight pigeon in flights_in_progress'
);

-- Bob (recipient) sees incoming flight BEFORE deliver_at
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);

SELECT is(
  (SELECT count(*)::integer FROM public.flights_in_progress),
  1,
  'Recipient can track incoming flight in flights_in_progress before deliver_at'
);

-- Eve (unrelated user) CANNOT see flight
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);

SELECT is_empty(
  $$SELECT id FROM public.flights_in_progress$$,
  'Unrelated user cannot see flights in flights_in_progress'
);

-- anon CANNOT query flights_in_progress
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '{}', true);
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT throws_ok(
  $$SELECT id FROM public.flights_in_progress$$,
  '42501',
  NULL,
  'anon is denied SELECT on flights_in_progress'
);

-- ---------------------------------------------------------------------------
-- 5. Escrow bypass / direct write prevention on public.messages
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;

-- Bob (recipient) cannot INSERT directly
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);

SELECT throws_ok(
  $$
    INSERT INTO public.messages (
      sender_id, recipient_id, ciphertext, nonce, origin_point, dest_point, sent_at, deliver_at
    )
    VALUES (
      '22222222-2222-2222-2222-222222222222'::uuid,
      '11111111-1111-1111-1111-111111111111'::uuid,
      'forged',
      'forged',
      extensions.ST_SetSRID(extensions.ST_MakePoint(0, 0), 4326)::extensions.geography,
      extensions.ST_SetSRID(extensions.ST_MakePoint(0, 0), 4326)::extensions.geography,
      now() - interval '1 hour',
      now() - interval '1 minute'
    )
  $$,
  '42501',
  NULL,
  'Direct INSERT into messages is blocked by RLS'
);

-- Alice (sender) cannot INSERT directly to forge deliver_at
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);

SELECT throws_ok(
  $$
    INSERT INTO public.messages (
      sender_id, recipient_id, ciphertext, nonce, origin_point, dest_point, sent_at, deliver_at
    )
    VALUES (
      '11111111-1111-1111-1111-111111111111'::uuid,
      '22222222-2222-2222-2222-222222222222'::uuid,
      'forged',
      'forged',
      extensions.ST_SetSRID(extensions.ST_MakePoint(0, 0), 4326)::extensions.geography,
      extensions.ST_SetSRID(extensions.ST_MakePoint(0, 0), 4326)::extensions.geography,
      now(),
      now()
    )
  $$,
  '42501',
  NULL,
  'Sender cannot bypass send_pigeon() with direct INSERT'
);

-- Bob attempts to backdate deliver_at via UPDATE (blocked by RLS: 0 rows updated)
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);

UPDATE public.messages
SET deliver_at = now() - interval '1 hour';

SELECT is_empty(
  $$SELECT id FROM public.messages$$,
  'Recipient UPDATE cannot backdate deliver_at to unlock escrow'
);

-- Alice attempts to DELETE her sent message (blocked by RLS: 0 rows deleted)
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);

DELETE FROM public.messages;

SELECT is(
  (SELECT count(*)::integer FROM public.messages),
  1,
  'Sender DELETE cannot remove rows from messages'
);

-- ---------------------------------------------------------------------------
-- 6. Post-delivery escrow unlock (deliver_at <= now())
-- ---------------------------------------------------------------------------
RESET ROLE;
UPDATE public.messages
SET sent_at = now() - interval '25 seconds',
    deliver_at = now() - interval '1 second'
WHERE sender_id = '11111111-1111-1111-1111-111111111111'::uuid
  AND recipient_id = '22222222-2222-2222-2222-222222222222'::uuid;

-- Bob (recipient) CAN now read ciphertext and nonce
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);

SELECT results_eq(
  $$SELECT ciphertext, nonce FROM public.messages$$,
  $$VALUES ('sealed_ciphertext_v1'::text, 'sealed_nonce_v1'::text)$$,
  'Recipient can read ciphertext and nonce once deliver_at <= now()'
);

-- Eve (unrelated user) STILL CANNOT read after deliver_at <= now()
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);

SELECT is_empty(
  $$SELECT id FROM public.messages$$,
  'Unrelated user still cannot read message after deliver_at <= now()'
);

-- anon STILL CANNOT read after deliver_at <= now()
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '{}', true);
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT is_empty(
  $$SELECT id FROM public.messages$$,
  'anon still cannot read message after deliver_at <= now()'
);

-- ---------------------------------------------------------------------------
-- 7. Internal cron helper privilege boundary
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.trigger_pigeon_landing_pushes()$$,
  '42501',
  NULL,
  'authenticated role cannot execute trigger_pigeon_landing_pushes()'
);

SET LOCAL ROLE anon;
SELECT throws_ok(
  $$SELECT public.trigger_pigeon_landing_pushes()$$,
  '42501',
  NULL,
  'anon role cannot execute trigger_pigeon_landing_pushes()'
);

SELECT * FROM finish();
ROLLBACK;
