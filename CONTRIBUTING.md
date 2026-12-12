# Contributing to Loftpost

Thank you for your interest in contributing to **Loftpost**! Whether you're fixing a bug, improving the UI, hardening cryptography, or updating docs, your help is welcome.

## Getting Started

1. **Fork** the repository and clone your fork locally.
2. Install **Flutter `3.50.0`** (we recommend using [FVM](https://fvm.app/) — the version is pinned in `.fvmrc`).
3. Install dependencies and run the app in **Demo Mode** (no backend required):
   ```bash
   fvm flutter pub get
   fvm flutter run -d chrome
   ```
4. If you are working on backend features, copy `.env.example` to `.env` and start local Supabase:
   ```bash
   cp .env.example .env
   supabase start
   supabase db reset
   ```

## Before Opening a Pull Request

Please make sure your changes pass static analysis and all unit/widget tests:

```bash
fvm flutter analyze
fvm flutter test
```

## Guidelines

- **Keep secrets out of Git:** Never commit `.env`, `supabase/.env`, VAPID private keys, or service-role keys.
- **Keep E2EE guarantees intact:** Plaintext message bodies and unwrapped X25519 private keys must never leave the client.
- **Keep exact GPS off the server:** Only snapped Uber H3 Resolution 9 cells may be uploaded.
- **Focused PRs:** Keep pull requests scoped to a single feature or fix and describe the change clearly.
