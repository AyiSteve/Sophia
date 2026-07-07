# Sophie — Security Posture

How user data is protected, what's already in place, and the known gaps.

## Data flows & where data lives

| Data | Where it lives | Protection |
|---|---|---|
| Google OAuth session | google_sign_in / Firebase (native Keychain) | OS-managed, device-bound |
| Firebase ID token | firebase_auth (native) | Short-lived, refreshed |
| Personalization profile + Sophie memory | On-device Keychain, per-uid keys | `appSecureStorage` (hardened) |
| AI-access switches | On-device Keychain, per-uid keys | `appSecureStorage` (hardened) |
| Email / Calendar / Docs / Tasks content | **Not stored by Sophie** — fetched live from Google per request | Never persisted locally |
| Usage metrics (token counts, user registry) | Firestore | Auth-gated security rules; **no content**, only counts/email |
| Anthropic API key (dev) | `lib/core/config/secrets.dart` | git-ignored; see gap below |

## What's already in place ✅

- **Transport**: every network call is HTTPS — `api.anthropic.com`, `*.googleapis.com`, the Cloud Function proxy. iOS App Transport Security enforces TLS.
- **At-rest secrets**: all on-device secrets go through one hardened store —
  `lib/core/secure/secure_storage.dart` (`appSecureStorage`):
  - iOS Keychain accessibility `first_unlock_this_device` — unreadable before
    first unlock after boot, **excluded from iCloud Keychain sync and from
    encrypted backups** (can't be restored onto another device).
  - `synchronizable: false` — never leaves the device.
- **No content at rest**: email bodies, document text, and calendar details are
  fetched live and never written to disk or to Firestore.
- **Telemetry/logging redaction**: telemetry, Crashlytics, and the bug-report
  diagnostics record **metadata only** — operation name, status, error code,
  timing, anonymized (FNV-1a hashed) uid. Never bodies, tokens, or AI prompts.
  No `print`/`debugPrint` of sensitive data anywhere in `lib/`.
- **Per-service AI access control**: the user can revoke Claude's access to
  Calendar / Gmail / Tasks / Docs (Profile → Sophie's access). A revoked
  service's tools are withheld from the model entirely.
- **Approval gate**: Sophie cannot send, edit, or delete anything without an
  explicit in-app approval prompt.
- **Secrets out of git**: `secrets.dart`, `GoogleService-Info.plist`,
  `google-services.json`, `firebase_options.dart` are git-ignored.

## Known gaps / production hardening

### 1. Anthropic API key in the client (HIGH — fix before public release)
For local dev, `secrets.dart` holds a real Anthropic key and the app calls
Anthropic directly. **A shipped app binary is extractable**, so a production
build must NOT contain the key. The fix already exists in design: deploy the
`claudeProxy` Cloud Function (see `SETUP_BACKEND.md`) and leave `_anthropicLocal`
blank — the client then routes through the proxy with the user's Firebase token,
and the key only ever lives server-side as a secret.
- **Action:** rotate the key that was used in dev (assume it's compromised),
  deploy the proxy, ship with no embedded key.

### 2. Firestore metrics use client-side writes (MEDIUM)
The usage counters are incremented by the client, so a signed-in user could
inflate them. Acceptable for internal metrics; not tamper-proof. Move the
increment into the proxy Cloud Function when it ships, then make the counters
client-read-only. (See `SETUP_FIRESTORE.md`.)

### 3. No app-level lock (OPTIONAL)
Anyone who can unlock the phone can open Sophie. A biometric (Face ID / passcode)
gate on launch would add a second factor for the email/calendar/docs the app can
reach. Not yet implemented — candidate next step.

## If you find a vulnerability
This is a pre-release MVP. File details privately with the maintainer; do not
open a public issue with reproduction steps.
