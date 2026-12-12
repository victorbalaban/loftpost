# Security Policy

## Supported Versions

Security updates are applied to the latest `main` branch.

## Reporting a Vulnerability

Loftpost is a privacy-first application that relies on client-side E2EE (X25519 + HKDF-SHA256 + AES-256-GCM), Argon2id / WebAuthn PRF key wrapping, and PostgreSQL RLS escrow.

If you discover a security vulnerability (for example, in the cryptography, key recovery, RLS escrow policies, or Edge Function authentication):

1. **Please do not open a public GitHub issue** for sensitive vulnerabilities.
2. Instead, report it privately using **GitHub Security Advisories** (**Security → Advisories → Report a vulnerability** on this repository).
3. Include a clear description of the issue, steps to reproduce, and potential impact.

We will acknowledge your report as soon as possible and coordinate a fix before public disclosure.
