# Sophie — Internal Admin Dashboard (design)

> Status: **DESIGN ONLY — roadmap Phase 9, post-MVP, deprioritized.**
> Do **not** build this before the mobile MVP ships. **Not** a consumer web app.
> This document defines the architecture so the data is safe to expose later.

## 1. Purpose & audience

A **developer/admin-only** console (not for regular users) to monitor:

- **App health** — crashes, non-fatal errors, app version adoption.
- **User sync status** — last successful sync, stale/failing accounts.
- **Google OAuth status** — which scopes are granted, silent-refresh failures,
  consent gaps (e.g. the Drive/Gmail scope-grant issues seen in dev).
- **API errors** — Anthropic (Claude) call failures, Google API failures by type.
- **Failed reminders** — notifications that didn't schedule/fire.
- **Failed document edits** — Docs write/append failures.
- **AI usage (future)** — request counts, token spend, per-feature usage.

## 2. Why this is cheap to add later

Sophie's architecture already produces exactly the right signal. **Every service
call returns a typed `Result<T>` = `Success | Err(Failure)`** with a typed failure
(`NetworkFailure`, `AuthFailure`, `PermissionFailure`, `ValidationFailure`, …).
That single seam is the natural instrumentation point — wrap it once and every
Calendar/Docs/Gmail/AI operation emits a structured status event without touching
feature code. There is already a backend (`claudeProxy` Cloud Function) and
Firebase Auth, so the admin endpoints + identity model have a home.

## 3. Data flow

```
 Mobile app (Sophie)                  Anthropic proxy / backend
 ┌────────────────────┐               ┌──────────────────────────┐
 │ services (Result)  │               │ claudeProxy + admin fns  │
 │   │ success/Failure │               │  (verify admin claim)    │
 │   ▼                 │               └───────────┬──────────────┘
 │ TelemetryService    │── events ──┐               │ read (admin only)
 │  - Crashlytics      │            ▼               ▼
 │  - health writes    │      Firestore        Admin Dashboard
 └────────────────────┘   (admin-only data)   (internal web/Flutter-web)
        │ crashes/non-fatals
        ▼
   Firebase Crashlytics  ───────────────────────►  (console + dashboard)
```

Two sinks, by data type:
1. **Crashes & non-fatal errors → Firebase Crashlytics** (purpose-built, free,
   native crash capture, breadcrumbs, alerting). The dashboard links out to it
   or reads its BigQuery export.
2. **Structured operation/health events → Firestore** (admin-only paths) for the
   metrics the dashboard charts (sync status, OAuth status, op success rates).

## 4. Safe-exposure model (the important part)

The hard requirement is that **admin/debug data is never reachable by regular
users**. Three layers:

1. **Admin identity = Firebase Auth custom claims.** Set `admin: true` on a few
   developer accounts via the Admin SDK (a one-off script / protected callable) —
   **never** client-settable. The mobile app never grants admin to anyone.
2. **Read path is admin-gated.** The dashboard reads through Cloud Function
   endpoints that call `verifyIdToken` and **reject anyone without the `admin`
   claim** (same pattern as `claudeProxy`). Direct Firestore reads of admin
   collections are denied to clients by security rules:
   ```
   match /admin/{document=**} {
     allow read, write: if false; // server-only (Admin SDK / admin-claim fns)
   }
   match /users/{uid}/health/{doc} {
     allow read:  if request.auth.token.admin == true || request.auth.uid == uid;
     allow write: if request.auth.uid == uid; // app writes its own health
   }
   ```
3. **Minimize & redact.** Log **metadata, not content**: operation name, status,
   typed error code, latency, app version, a salted/hashed uid — **never** email
   bodies, doc contents, message text, or tokens. This keeps the admin surface
   low-risk and privacy-safe.

## 5. What the app emits (MVP-aligned instrumentation, Phase 7)

This is the only part that touches the mobile app, and it's small. It is **not**
the dashboard — it's the data the dashboard will later read.

- `firebase_crashlytics`: uncaught Flutter/Dart errors → `recordError`;
  zone errors via `runZonedGuarded` / `FlutterError.onError`.
- `TelemetryService` (a thin cross-cutting wrapper around the `Result` seam):
  - `op(name, run)` → times the call, on `Err` records a Crashlytics non-fatal
    `{operation, errorType, code}` and updates the user health doc.
  - `oauth(event)` → records sign-in/silent-refresh/scope-grant outcomes.
- Per-user **health doc** `users/{uid}/health`: `{ appVersion, lastSyncAt,
  grantedScopes, lastErrorAt, lastErrorType }` — admin-readable, charts "who's
  failing / who's stale."
- Failed reminders / failed doc edits: emit the same `op()` event on their
  Failure path (the `Result` already carries it).

Dependencies this adds when prioritized: `firebase_crashlytics` (+ optionally
`firebase_analytics`), and **enabling Cloud Firestore** in the Firebase project
with the rules above. None of it blocks the mobile MVP; it can land during
Hardening.

## 6. The dashboard itself (Phase 9, later)

- A **small internal admin app**, not a consumer site. Cheapest viable forms, in
  order: (a) Firebase console + Crashlytics + a couple of saved Firestore/BigQuery
  queries; (b) a lightweight internal tool (e.g. Retool) over the admin Cloud
  Functions; (c) a minimal **Flutter-web admin build** reusing the existing
  models/services, gated behind the `admin` claim.
- Reads **only** via admin-claim-gated endpoints / admin Firestore queries.
- Views: health overview, error feed (by type/feature), OAuth/scope status per
  user, failed-reminder & failed-doc-edit lists, and (later) AI usage/token spend.

## 7. Explicit non-goals for MVP

- ❌ No admin dashboard UI / web app yet.
- ❌ No consumer web app.
- ❌ No logging of user content (bodies, doc text, messages, tokens).
- ✅ MVP focus stays: mobile app, Firebase logging (Crashlytics), error tracking,
  Google OAuth status, Calendar/Docs operation status — all emitted from the app,
  surfaced by the dashboard **later**.
