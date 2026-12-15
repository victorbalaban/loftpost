---
name: supabase-deploy
description: >-
  Use this skill whenever modifying, testing, or deploying Supabase database
  schema, migrations, RLS policies, RPCs, pg_cron jobs, or Deno Edge Functions
  (`send-push`, `delete-account`) in Loftpost.
---

# Supabase Development & Deployment Runbook

GitHub Actions (`.github/workflows/deploy-pages.yml`) **only** deploys the Flutter Web PWA. Any change in `supabase/migrations/` or `supabase/functions/` **must** be deployed separately using the Supabase CLI.

## 1. Security & Secrets Rules

- **Never** read, print, or commit `.env`, `supabase/.env`, `VAPID_PRIVATE_KEY`, `CRON_SHARED_SECRET`, or `SUPABASE_SERVICE_ROLE_KEY`.
- Never hardcode project refs, URLs, or secrets into SQL migrations or Edge Functions. `pg_cron` reads `loftpost_project_url` and `loftpost_cron_secret` from Supabase Vault.

## 2. Database Schema & Migrations (`supabase/migrations/`)

1. **Create a new migration** (never edit already-pushed historical migrations):
   ```bash
   supabase migration new <descriptive_name>
   ```
2. **Checklist for new tables, views, or RPCs:**
   - Preserve the RLS escrow invariant on `messages`: recipients may only select rows when `deliver_at <= now()`.
   - Keep `flights_in_progress` payload-free (no `ciphertext` or `nonce`).
   - Add explicit `GRANT` statements when needed:
     - `authenticated` role grants for client-accessible tables/views/functions (see `20261212000005_grant_table_privileges.sql`).
     - `service_role` grants if `send-push` or another Edge Function queries/updates the table (see `20261214000008_grant_service_role_push_privileges.sql`).
3. **Test locally with Docker:**
   ```bash
   supabase start
   supabase db reset
   ```
   Run the Flutter app against local Supabase:
   ```bash
   fvm flutter run -d chrome --dart-define-from-file=.env
   ```
4. **Deploy migrations to remote Supabase:**
   Confirm with the user before mutating production, then run:
   ```bash
   supabase db push
   ```
   *(On Supabase CLI v3+, pass `--remote`: `supabase db push --remote`.)*

## 3. Edge Functions (`supabase/functions/`)

Current functions (configured in `supabase/config.toml`):

| Function | `verify_jwt` | Auth / Secrets | Purpose |
| :--- | :--- | :--- | :--- |
| `send-push` | `false` | `CRON_SHARED_SECRET`, `VAPID_SUBJECT`, `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY` | Content-free Web Push (`@negrel/webpush`) & `410 Gone` pruning |
| `delete-account` | `true` | Caller JWT + `SUPABASE_SERVICE_ROLE_KEY` | Permanently deletes caller's `auth.users` row |

### Test Locally
```bash
supabase functions serve send-push --env-file supabase/.env --no-verify-jwt
```

### Deploy to Remote Supabase
Confirm with the user before deploying to production, then deploy the changed function(s) with the matching JWT flag:
```bash
# If send-push changed:
supabase functions deploy send-push --no-verify-jwt

# If delete-account changed:
supabase functions deploy delete-account
```

### Secrets & Vault (One-Time or When Rotating)
- Edge Function secrets:
  ```bash
  supabase secrets set \
    VAPID_SUBJECT=mailto:<email> \
    VAPID_PUBLIC_KEY=<public-key> \
    VAPID_PRIVATE_KEY=<private-key> \
    CRON_SHARED_SECRET=<random-32-byte-hex>
  ```
- `pg_cron` Vault secrets (run in Supabase SQL Editor if rotating):
  ```sql
  SELECT vault.create_secret('https://<project-ref>.supabase.co', 'loftpost_project_url');
  SELECT vault.create_secret('<same-cron-shared-secret>', 'loftpost_cron_secret');
  ```
