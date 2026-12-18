<div align="center">
  <img src="assets/logo.svg" width="96" height="96" alt="Loftpost Logo" />
  <h1>Loftpost</h1>
  <p><strong>An open-source, privacy-first "slow-cial" messaging PWA where end-to-end encrypted notes fly at homing-pigeon speed (~80 km/h) across a live map and stay sealed in server escrow until they land.</strong></p>

  <p>
    <a href="https://victorbalaban.github.io/loftpost/"><img src="https://img.shields.io/badge/PWA-Live%20Demo-2E6F40?style=flat-square" alt="Live Demo" /></a>
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue?style=flat-square" alt="MIT License" /></a>
    <img src="https://img.shields.io/badge/Flutter-3.50.0-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter 3.50.0" />
    <img src="https://img.shields.io/badge/Supabase-PostGIS%20%2B%20RLS-3ECF8E?style=flat-square&logo=supabase&logoColor=white" alt="Supabase" />
  </p>
</div>

Built as a **100% self-hostable Flutter Web PWA** (Android APK compatible) backed by **Supabase** (PostgreSQL + PostGIS, Auth, Realtime, `pg_cron`, Deno Edge Functions) with **zero Firebase or Google Play Services dependencies**.

---

## Key Features

- **Pigeon-Speed Delivery Physics:** Server-side PostGIS geodesic distance (`ST_Distance`) at ~80 km/h with ±10% random wind variance and a 20-second minimum flight floor so nearby tests still animate smoothly.
- **True End-to-End Encryption (E2EE):** Client-side **X25519** key exchange + **HKDF-SHA256** + **AES-256-GCM** with fresh random 96-bit nonces per message. Plaintext messages and unwrapped private keys never leave the client.
- **Two-Layer Key Recovery (Safari Eviction-Safe):**
  - **Primary (Biometric):** WebAuthn **PRF** extension (`navigator.credentials`) + HKDF-SHA256 wrapping of the X25519 private key.
  - **Universal Fallback:** User-chosen recovery passphrase stretched with **Argon2id** wrapping the exact same X25519 private key in `key_backups`.
- **Zero Exact-GPS Uploads:** Foreground coarse location is snapped locally on-device to an **Uber H3 Resolution 9** hexagon (~200 m radius) before syncing `h3_cell` and `approx_point`.
- **PostgreSQL RLS Escrow:** Recipients cannot read `messages` rows (`ciphertext`, `nonce`) until `deliver_at <= now()`, enforced directly in PostgreSQL Row-Level Security. In-flight map tracking uses the payload-free `flights_in_progress` view.
- **Open-Source Web Push (VAPID):** Pure RFC 8291 Web Push via `PushManager`, `web/sw.js`, `pg_cron` + `pg_net`, and a Deno Edge Function (`jsr:@negrel/webpush`) that sends content-free `"Your pigeon has landed!"` alerts and prunes `410 Gone` subscriptions.
- **Demo Mode & Weather Flavor:** Interactive 10-second demo flights with `@pip_tokyo` using real client-side X25519/AES-GCM encryption, Open-Meteo surface wind modifiers, quirky mid-flight pigeon status updates, and flight distance badges.

---

## Technologies Used

| Layer | Technologies |
| :--- | :--- |
| **Frontend / PWA** | [Flutter](https://flutter.dev/) (`3.50.0`), [Riverpod](https://riverpod.dev/), [flutter_map](https://docs.fleaflet.dev/) + OpenStreetMap tiles, Custom Service Worker (`web/sw.js`) |
| **Cryptography** | [cryptography](https://pub.dev/packages/cryptography) / `cryptography_flutter` — **X25519** ECDH, **HKDF-SHA256**, **AES-256-GCM**, **Argon2id**, WebAuthn **PRF** |
| **Geolocation & Spatial** | [geolocator](https://pub.dev/packages/geolocator), [Uber H3](https://h3geo.org/) (`h3_flutter` + self-hosted `h3-js`), `latlong2`, PostGIS (`ST_Distance`) |
| **Backend & Escrow** | [Supabase](https://supabase.com/) — PostgreSQL + PostGIS, Auth, Realtime, Row-Level Security (RLS), `pg_cron` + `pg_net` |
| **Serverless & Push** | [Deno](https://deno.com/) Edge Functions, RFC 8291 Web Push (`jsr:@negrel/webpush`) with VAPID |
| **Weather Flavor** | [Open-Meteo API](https://open-meteo.com/) (keyless surface wind data) |

---

## Architecture

```mermaid
flowchart LR
  subgraph Client["Flutter Web PWA / Android"]
    UI["Map & Chat UI (flutter_map)"]
    Geo["H3 Res 9 Snapper (h3_flutter)"]
    Crypto["E2EE Vault (X25519 + AES-256-GCM + Argon2id + WebAuthn PRF)"]
    SW["Service Worker (web/sw.js)"]
  end

  subgraph Supabase["Self-Hosted or Cloud Supabase"]
    Auth["Supabase Auth"]
    DB["PostgreSQL + PostGIS (RLS Escrow + send_pigeon RPC + flights_in_progress)"]
    Cron["pg_cron + pg_net (1-min check)"]
    Edge["Deno Edge Function (send-push / @negrel/webpush)"]
  end

  Weather["Open-Meteo API (keyless wind flavor)"]
  PushSvc["Browser Push Service (Apple / Mozilla / Chromium)"]

  Geo -->|"~200m H3 cell center"| DB
  Crypto -->|"ciphertext + nonce"| DB
  DB -->|"flights_in_progress (no ciphertext)"| UI
  DB -->|"messages (only when deliver_at <= now())"| Crypto
  UI --> Weather
  Cron -->|"due recipient_ids"| Edge
  Edge -->|"VAPID content-free alert"| PushSvc
  PushSvc --> SW
```

---

## Repository Structure

```text
loftpost/
├── .github/
│   └── workflows/
│       └── deploy-pages.yml  # Automated test + GitHub Pages PWA deploy
├── assets/
│   └── logo.svg
├── lib/
│   ├── core/                 # --dart-define config, theme, Supabase provider
│   ├── crypto/               # X25519, AES-256-GCM, Argon2id, WebAuthn PRF JS interop
│   ├── geo/                  # H3 Resolution 9 snapping, great-circle interpolation
│   ├── push/                 # VAPID PushManager interop & iOS install banner
│   └── features/             # Auth/Unlock, Map Tracker, E2EE Chat, Demo Mode, Weather
├── web/
│   ├── index.html
│   ├── manifest.json         # display: standalone
│   ├── flutter_bootstrap.js
│   ├── sw.js                 # Offline shell cache + Web Push listener
│   └── vendor/               # Self-hosted h3-js
├── supabase/
│   ├── config.toml
│   ├── migrations/           # PostGIS, schema, RLS escrow, send_pigeon RPC, pg_cron
│   └── functions/
│       └── send-push/        # Deno Edge Function using standard Web Push + VAPID
├── test/
├── .env.example
├── LICENSE                   # MIT
└── README.md
```

---

## Getting Started

### 1. Prerequisites
- **Flutter `3.50.0+`** (managed via `fvm` or `flutter`)
- **Docker** (for local Supabase) + **Supabase CLI** (`supabase`)
- **Node/Deno** (only for generating VAPID keys or running Edge Functions locally)

### 2. Try Demo Mode Immediately (No Backend Required)
```bash
fvm flutter pub get
fvm flutter run -d chrome
```
Click **Try Demo Mode** on the sign-in screen to test real client-side X25519 + AES-256-GCM encryption, 10-second transcontinental flights, Open-Meteo wind flavor, and landing notifications with no backend setup.

### 3. Generate VAPID Keys & Configure `.env`
```bash
cp .env.example .env
npx web-push generate-vapid-keys
```
Fill in `.env` with `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `VAPID_PUBLIC_KEY` (plus optional `TURNSTILE_SITE_KEY` if you enable Cloudflare Turnstile CAPTCHA). **Never commit `.env`, `TURNSTILE` secret keys, or private VAPID keys.**

### 4. Run Local Supabase (Docker)
```bash
supabase start
supabase db reset
```
This applies all SQL migrations in `supabase/migrations/`:
1. `20261212000001_init_schema.sql` — PostGIS, `profiles`, `key_backups`, `push_subscriptions`, `messages`.
2. `20261212000002_rls_and_views.sql` — RLS escrow on `messages` and `flights_in_progress` view.
3. `20261212000003_send_pigeon_rpc.sql` — `send_pigeon` geodesic flight RPC.
4. `20261212000004_push_cron.sql` — `pg_cron` + `pg_net` landing push trigger.
5. `20261212000005_grant_table_privileges.sql` — Explicit `authenticated` role table grants.
6. `20261212000006_friends_and_username_uniqueness.sql` — Case-insensitive usernames, mutual friendships, and friends-only visibility.
7. `20261212000007_profile_customization.sql` — Profile `display_name`, `bio`, and `avatar_id`.
8. `20261214000008_grant_service_role_push_privileges.sql` — Explicit `service_role` grants on `push_subscriptions` and `messages` for `send-push`.
9. `20261215000009_chat_read_cursors_and_friend_push.sql` — Per-peer `chat_read_cursors` and friend request Web Push notifications.
10. `20261218000010_security_hardening_and_rate_limits.sql` — Message/key bounds, HTTPS push endpoint checks, subscription cap, and per-user rate limits on `send_pigeon` & friend lookups.

Run the Flutter app against your `.env` configuration:
```bash
fvm flutter run -d chrome --dart-define-from-file=.env
```
To test Web Push locally, serve the Edge Function with your VAPID keys (for example in `supabase/.env`):
```bash
supabase functions serve send-push --env-file supabase/.env --no-verify-jwt
```

### 5. Deploy Backend to Supabase Free Tier (No Credit Card)
1. Create a free Supabase project and link it (`supabase link --project-ref <ref>`), then push all migrations (including `20261212000005` and `20261214000008` so both `authenticated` and `service_role` have the required table grants):
   ```bash
   supabase db push
   ```
   *(On Supabase CLI v3+, pass `--remote`: `supabase db push --remote`.)*
2. Set Edge Function secrets:
   ```bash
   supabase secrets set \
     VAPID_SUBJECT=mailto:you@example.com \
     VAPID_PUBLIC_KEY=<your-public-key> \
     VAPID_PRIVATE_KEY=<your-private-key> \
     CRON_SHARED_SECRET=<random-32-byte-hex>
   ```
3. Deploy the Edge Function:
   ```bash
   supabase functions deploy send-push --no-verify-jwt
   ```
4. Store the Vault secrets once in the Supabase SQL Editor so `pg_cron` can call `send-push`:
   ```sql
   SELECT vault.create_secret('https://<project-ref>.supabase.co', 'loftpost_project_url');
   SELECT vault.create_secret('<same-cron-shared-secret>', 'loftpost_cron_secret');
   ```
5. *(Recommended for production)* Enable **Cloudflare Turnstile CAPTCHA** to protect Sign Up / Sign In from bots:
   - In **Cloudflare Dashboard → Turnstile → Add Widget**, add your production hostnames and copy the **Site Key** and **Secret Key**.
   - In **Supabase Dashboard → Authentication → Bot and Abuse Protection**, enable **Captcha protection**, choose **Cloudflare Turnstile**, and paste the **Secret Key**.
   - Pass the **Site Key** via `TURNSTILE_SITE_KEY` in `.env` (local) or GitHub Repository Variables (CI). When `TURNSTILE_SITE_KEY` is unset, the widget is hidden so local development works without CAPTCHA.

### 6. Publish the PWA on GitHub Pages
This repository includes [`.github/workflows/deploy-pages.yml`](.github/workflows/deploy-pages.yml) to test, build, and deploy the release PWA automatically on every push to `main`:

1. On GitHub, go to **Settings → Pages** and set **Source** to **GitHub Actions**.
2. *(Optional, for live Supabase backend instead of Demo Mode)* Add these **Repository Variables** under **Settings → Secrets and variables → Actions → Variables**:
   - `SUPABASE_URL`
   - `SUPABASE_ANON_KEY`
   - `VAPID_PUBLIC_KEY`
   - `TURNSTILE_SITE_KEY` *(optional, if Cloudflare Turnstile CAPTCHA is enabled in Supabase Auth)*
3. Push to `main`. Your PWA will be live at `https://victorbalaban.github.io/loftpost/`.

> [!TIP]
> **Install on iPhone (iOS Safari):** Open the HTTPS GitHub Pages URL in **Safari**, tap **Share → Add to Home Screen**, and launch Loftpost from your Home Screen icon so it runs in standalone PWA mode (required by iOS for Web Push).

---

## Security & Threat Model

| Asset / Data | Protected From Server? | Details |
| :--- | :--- | :--- |
| **Message body (`plaintext`)** | **Yes** | Encrypted client-side via X25519 ECDH + HKDF-SHA256 + AES-256-GCM with `(sender_id, recipient_id)` AAD context binding. The server only stores `ciphertext` and `nonce`. |
| **X25519 Private Key** | **Yes** | Held only in volatile client memory while unlocked. Backed up in `key_backups` wrapped by Argon2id (passphrase) and/or WebAuthn PRF + HKDF (biometric passkey). |
| **Exact GPS Location** | **Yes** | Snapped client-side to Uber H3 Resolution 9 (~200 m radius) before upload; raw GPS coordinates are discarded locally. |
| **Early Message Access** | **Yes (Escrow)** | Enforced server-side by PostgreSQL RLS (`auth.uid() = recipient_id AND deliver_at <= now()`). Inspecting network traffic or changing the client clock cannot reveal `ciphertext` early. |
| **Metadata (`sender_id`, `recipient_id`, timestamps, H3 cell)** | **No (Observed by server)** | Required for routing, flight physics, and landing push alerts. Pushes contain only `"Your pigeon has landed!"` with zero message content. |

### Known Trade-offs
- **WebAuthn PRF Support:** Supported on Chrome 128+ and Safari 18+ (iOS 18 / macOS Sequoia). On unsupported browsers or third-party passkey managers that omit PRF results, Loftpost detects `prf.enabled = false` and relies on the mandatory Argon2id recovery passphrase backup.
- **No Forward Secrecy (MVP):** Loftpost uses a single long-term X25519 identity key per user so encrypted history remains recoverable across devices via `key_backups`. Per-message Double Ratchet keys can be layered in later if ephemeral sessions are desired.

---

## Contributing

Contributions, issues, and feature requests are welcome! Please read the [Contributing Guide](CONTRIBUTING.md) and [Code of Conduct](CODE_OF_CONDUCT.md) before opening a pull request.

To report a security vulnerability privately, see [SECURITY.md](SECURITY.md).

## License

Licensed under the [MIT License](LICENSE).
