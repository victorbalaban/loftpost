---
name: github-pages-pwa
description: >-
  Use this skill when building, testing, or modifying the Flutter Web PWA,
  Service Worker (`web/sw.js`), `web/flutter_bootstrap.js`, PWA update banner,
  or `.github/workflows/deploy-pages.yml` for GitHub Pages deployment.
---

# Flutter Web PWA & GitHub Pages Runbook

Loftpost is deployed as a Flutter Web PWA to GitHub Pages (`https://victorbalaban.github.io/loftpost/`) via `.github/workflows/deploy-pages.yml`.

## 1. Local Development & Pre-Push Verification

1. **Always use `fvm`** (version pinned in `.fvmrc`, currently `3.50.0`):
   ```bash
   fvm flutter pub get
   fvm flutter analyze
   fvm flutter test
   ```
2. **Run locally:**
   - **Demo Mode (no backend):**
     ```bash
     fvm flutter run -d chrome
     ```
   - **With local/remote Supabase (`.env` is gitignored):**
     ```bash
     fvm flutter run -d chrome --dart-define-from-file=.env
     ```
3. **Test a release web build locally** (mirrors CI):
   ```bash
   fvm flutter build web --release --base-href "/loftpost/" --dart-define-from-file=.env
   ```

## 2. Service Worker & PWA Update Mechanics

- **`web/flutter_bootstrap.js`:** Sets `serviceWorkerSettings: null` to disable Flutter's auto-generated `flutter_service_worker.js` so `web/sw.js` remains the sole Service Worker.
- **`web/sw.js`:**
  - Handles offline app-shell caching (`CACHE_NAME = 'loftpost-shell-v...'`) and RFC 8291 Web Push notifications.
  - Never intercepts cross-origin requests (Supabase, OpenStreetMap tiles, Open-Meteo).
  - Uses network-first for HTML navigation and stale-while-revalidate for same-origin static assets.
- **CI Cache Stamping:** In `.github/workflows/deploy-pages.yml`, the build job stamps `build/web/sw.js` with the commit SHA:
  ```bash
  sed -i -E "s/'loftpost-shell-v[^']*'/'loftpost-${GITHUB_SHA::8}'/" build/web/sw.js
  ```
  Do not break the `'loftpost-shell-v...'` pattern in `web/sw.js` or CI cache busting and `PwaUpdateBanner` (`lib/features/home/pwa_update_banner.dart`, `lib/core/pwa/pwa_update_client_web.dart`) will stop detecting new releases.

## 3. GitHub Pages CI/CD Pipeline

- **Trigger:** Push to `main` or manual `workflow_dispatch`.
- **Environment Injection:** Public client config is read from GitHub Actions **Repository Variables** (`vars.SUPABASE_URL`, `vars.SUPABASE_ANON_KEY`, `vars.VAPID_PUBLIC_KEY`) and passed as `--dart-define` flags. Never store `SUPABASE_SERVICE_ROLE_KEY`, `VAPID_PRIVATE_KEY`, or `CRON_SHARED_SECRET` in GitHub Actions Variables or client builds.
- **Reminder:** Pushing to `main` deploys the Web PWA only. If your change also touches `supabase/migrations/` or `supabase/functions/`, follow the `supabase-deploy` skill.
