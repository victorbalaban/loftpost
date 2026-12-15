# Loftpost — AI Agent Guide

Loftpost is an open-source, privacy-first "slow-cial" Flutter Web PWA (and Android-compatible app) where end-to-end encrypted messages fly across a live map at homing-pigeon speed (~80 km/h) and stay sealed in server escrow until they land.

---

## 1. Non-Negotiable Rules

### Secrets & Environment Variables
- **NEVER** read, print, log, hardcode, or commit `.env`, `supabase/.env`, `VAPID_PRIVATE_KEY`, `CRON_SHARED_SECRET`, `SUPABASE_SERVICE_ROLE_KEY`, or any API keys/tokens.
- Use `.env.example` as the only reference for variable names. Client-side config is injected at build/run time via `--dart-define` or `--dart-define-from-file=.env` (see `lib/core/config.dart`).
- Edge Function secrets live in `supabase secrets set` (prod) or `supabase/.env` (local, gitignored), and `pg_cron` secrets live in Supabase Vault (`vault.create_secret`).

### Privacy & Security Invariants
- **E2EE (`lib/crypto/`):** Plaintext message bodies and unwrapped X25519 private keys must **never** leave the client. Messages use X25519 ECDH + HKDF-SHA256 + AES-256-GCM with fresh 96-bit nonces. Private keys are backed up in `key_backups` wrapped by WebAuthn PRF + HKDF or Argon2id passphrase.
- **Location (`lib/geo/`):** Raw GPS coordinates must **never** be uploaded. Foreground location is snapped on-device to an Uber H3 Resolution 9 cell (~200 m radius) via `h3_flutter` / `web/vendor/h3-js.umd.js` before syncing `h3_cell` and `approx_point`.
- **RLS Escrow (`supabase/migrations/`):** Recipients cannot read `messages` rows (`ciphertext`, `nonce`) until `deliver_at <= now()`, enforced by PostgreSQL Row-Level Security. In-flight map tracking uses the payload-free `flights_in_progress` view.

### Tooling (`fvm`) & Verification
- Flutter is pinned in `.fvmrc` (`3.50.0`). **Always** prefix Flutter/Dart commands with `fvm` (`fvm flutter ...`, `fvm dart ...`), never bare `flutter`.
- Before finishing any code change, run:
  ```bash
  fvm flutter analyze
  fvm flutter test
  ```
- When modifying UI, follow the Sketch Hand-Drawn design system in `DESIGN.md` and `lib/core/theme/` (`AppColors.of(context)`, `AppRadii`, `AppSpacing`, `AppShadows`, `AppTheme.sketchBox`).

---

## 2. Architecture & Codebase Map

- **Entry & Routing:** `lib/main.dart` initializes `Supabase` only when `AppConfig.isSupabaseConfigured` is true. `lib/core/app_router.dart` (`AppRouter`) uses `go_router` + `flutter_riverpod` to redirect between `/loading`, `/auth`, `/unlock`, `/demo`, and the `StatefulShellRoute.indexedStack` branches (`/map`, `/messages/:peerId`, `/profile`) based on `demoControllerProvider` and `authControllerProvider` (`VaultStage`).
- **Platform Interop:** Browser-only APIs use conditional imports (`*_stub.dart` vs `*_web.dart`) with `package:web` and `dart:js_interop` (WebAuthn PRF, PushManager, Badging API, PWA update events, theme persistence, external links).
- **Directories:**
  - `lib/core/` — `--dart-define` config (`config.dart`), router, Supabase provider, theme tokens, PWA update client (`pwa/`), shared sketch widgets.
  - `lib/crypto/` — `e2ee_service.dart`, `key_wrapping.dart`, `webauthn_prf*.dart`.
  - `lib/geo/` — `h3_location_service.dart`, `great_circle.dart`.
  - `lib/push/` — `push_controller.dart`, `web_push_client*.dart`, `web_badge_client*.dart`, `ios_install_banner.dart`.
  - `lib/features/` — `auth/`, `flights/` (map, controller, repo, Open-Meteo wind, gamification), `chat/`, `friends/`, `profile/`, `home/` (shell, banners), `demo/` (10s offline-capable demo with `@pip_tokyo`).
  - `web/` — `index.html`, `manifest.json`, `flutter_bootstrap.js` (disables Flutter's default SW), `sw.js` (offline shell + Web Push), `vendor/h3-js.umd.js`.
  - `supabase/` — `config.toml`, `migrations/` (`000001`+), `functions/` (`send-push`, `delete-account`).
  - `test/` — Unit and widget tests mirroring `lib/`.

---

## 3. Deployment & Runbooks (Skills)

**Critical deployment boundary:** GitHub Actions (`.github/workflows/deploy-pages.yml`) **only** builds and deploys the Flutter Web PWA to GitHub Pages on push to `main`. It does **not** deploy Supabase database migrations or Edge Functions.

- **Supabase changes (SQL, RLS, RPCs, Edge Functions):** Activate the `supabase-deploy` skill (`.agents/skills/supabase-deploy/SKILL.md`). Any change under `supabase/migrations/` or `supabase/functions/` requires explicit local testing and remote deployment via the `supabase` CLI (`supabase db push`, `supabase functions deploy`).
- **Web PWA & GitHub Pages changes (`web/`, `lib/core/pwa/`, CI):** Activate the `github-pages-pwa` skill (`.agents/skills/github-pages-pwa/SKILL.md`).
