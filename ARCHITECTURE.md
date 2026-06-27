# Sophie — System Architecture & Build Plan

> Status: **PROPOSAL — awaiting approval.** No application code written yet.
> Version: 0.1 · Date: 2026-06-04

Sophie is an AI-ready life-management platform. This document defines the foundation
(Data Layer → Action Layer) that a future AI Layer will drive. The guiding constraint:
**every capability is exposed as a callable service so an agent can invoke it later.**

---

## 1. System Architecture

### 1.1 Layered model

```
┌─────────────────────────────────────────────────────────────┐
│  PRESENTATION  (Flutter widgets, screens, Riverpod consumers) │
├─────────────────────────────────────────────────────────────┤
│  APPLICATION   (Riverpod controllers / providers, view-models)│
├─────────────────────────────────────────────────────────────┤
│  DOMAIN        (Entities, Repository interfaces, UseCases,     │
│                 Service contracts — the "AI-callable" surface) │
├─────────────────────────────────────────────────────────────┤
│  DATA          (Repository impls, DTOs, mappers,              │
│                 data sources: Firestore / Google APIs / local)│
└─────────────────────────────────────────────────────────────┘
        │                          │                      │
   Firestore SDK            Google REST APIs        Local (Drift/Hive,
   Firebase Auth         (Calendar/Drive/Docs)      flutter_local_notif)
```

Dependencies point **inward only**. Presentation knows Application; Application knows
Domain; Data implements Domain interfaces. Domain depends on nothing Flutter- or
Firebase-specific — it is pure Dart. This is what keeps the codebase testable and lets us
swap Google for another provider later without touching business rules.

### 1.2 The AI-readiness seam

The **Domain service contracts** are the single most important architectural decision.
Each feature exposes an abstract service with a verb-oriented, parameter-object API:

```dart
abstract interface class CalendarService {
  Future<Result<CalendarEvent>> createEvent(CreateEventCommand cmd);
  Future<Result<CalendarEvent>> updateEvent(UpdateEventCommand cmd);
  Future<Result<void>>          deleteEvent(DeleteEventCommand cmd);
  Future<Result<List<CalendarEvent>>> listEvents(ListEventsQuery q);
}
```

Today the UI calls these. Tomorrow an `AiOrchestrator` maps a natural-language intent
("Schedule dentist appointment next Tuesday at 3pm") to a `CreateEventCommand` and calls
the *exact same method*. Because every command is a serializable value object, these
contracts double as a **function-calling schema** for an LLM with zero rework.

Design rules that make this true:
- Services take **Command/Query objects**, never loose positional args.
- Commands are plain serializable data (`toJson`/`fromJson`) → directly become tool schemas.
- Services return a `Result<T>` (success | typed failure), never throw across the seam →
  an agent gets structured, recoverable outcomes.
- No UI types (BuildContext, widgets) ever cross into a service.

### 1.3 Runtime / sync model

- **Firestore is the source of truth** for Sophie-native data (tasks, reminders, journals,
  habits, goals, document links).
- **Google services are the source of truth** for their own data (Calendar events live in
  Google Calendar; Docs live in Drive). Sophie holds **cached mirrors + linkage metadata**,
  not the master copy, to avoid a two-master conflict nightmare.
- **Offline-first**: Firestore offline persistence is enabled; local writes queue and sync.
- **Cloud Functions** handle: token refresh brokering, webhook/push-channel receivers for
  Google Calendar change notifications, and any privileged server-side mutation.

```
Flutter app ──┬── Firestore (native data, offline cache) ──┐
              │                                            ├── Cloud Functions
              ├── Google Calendar/Drive/Docs REST ─────────┘   (sync broker, webhooks,
              │                                                  token refresh)
              └── Local notifications (device)
```

### 1.4 State management (Riverpod)

- `riverpod` v2 with code-gen (`riverpod_generator`) for type-safe providers.
- Layering: `Repository providers` → `Service providers` → `Controller (AsyncNotifier)
  providers` → widgets watch controllers.
- Async UI state via `AsyncValue<T>` (loading / data / error) — no manual flags.

---

## 2. Database Design (Firestore)

Firestore is document-oriented; we model for the app's read patterns (per-user dashboards,
date-range queries). **All native data is namespaced under the user** for simple security
rules and natural data isolation.

### 2.1 Collection map

```
users/{uid}
  ├─ profile           (single doc fields on the user doc)
  ├─ tasks/{taskId}
  ├─ reminders/{reminderId}
  ├─ eventLinks/{eventId}      (mirror/link to a Google Calendar event)
  ├─ documents/{docId}         (link/metadata to a Google Doc)
  ├─ journals/{journalId}
  ├─ habits/{habitId}
  │    └─ entries/{entryId}    (per-day completion records)
  ├─ goals/{goalId}
  └─ integrations/{provider}   (e.g. "google": scopes, status — NO raw tokens here)
```

> **Tokens are never stored in Firestore in plaintext.** OAuth refresh tokens live either
> in (a) secure device storage via `flutter_secure_storage`, or (b) server-side in a
> Cloud Functions-only collection guarded by rules that deny all client access. Decision
> in §4.3.

### 2.2 Core document shapes

**users/{uid}**
```jsonc
{
  "displayName": "string",
  "email": "string",
  "photoUrl": "string?",
  "createdAt": "Timestamp",
  "settings": {
    "timezone": "America/Los_Angeles",
    "notificationsEnabled": true,
    "defaultCalendarId": "string?"
  }
}
```

**tasks/{taskId}**
```jsonc
{
  "title": "string",
  "notes": "string?",
  "status": "open | inProgress | done | archived",
  "priority": "none | low | medium | high",
  "dueAt": "Timestamp?",
  "category": "string?",          // e.g. "Work", "Personal"
  "tags": ["string"],
  "completedAt": "Timestamp?",
  "reminderId": "string?",        // optional linked reminder
  "createdAt": "Timestamp",
  "updatedAt": "Timestamp",
  "source": "user | ai"           // provenance — future AI writes are tagged
}
```

**reminders/{reminderId}**
```jsonc
{
  "title": "string",
  "body": "string?",
  "triggerAt": "Timestamp",
  "recurrence": "string?",        // RRULE string, null = one-shot
  "localNotificationId": 12345,   // int handle for flutter_local_notifications
  "status": "scheduled | fired | dismissed | cancelled",
  "linkedTaskId": "string?",
  "createdAt": "Timestamp",
  "source": "user | ai"
}
```

**eventLinks/{eventId}**  (mirror of a Google Calendar event)
```jsonc
{
  "googleEventId": "string",
  "calendarId": "string",
  "title": "string",
  "start": "Timestamp",
  "end": "Timestamp",
  "allDay": false,
  "location": "string?",
  "lastSyncedAt": "Timestamp",
  "syncState": "synced | pendingPush | pendingPull | conflict"
}
```

**documents/{docId}**  (link to a Google Doc)
```jsonc
{
  "googleFileId": "string",
  "title": "string",
  "mimeType": "application/vnd.google-apps.document",
  "webViewLink": "string",
  "createdBySophie": true,
  "tags": ["string"],
  "lastSyncedAt": "Timestamp",
  "source": "user | ai"
}
```

**journals / habits / goals** — defined fully in Step 5 (models). Sketched: journals hold
`{title, body, mood, date, tags}`; habits hold `{name, cadence, targetPerPeriod}` with
`entries` subcollection `{date, completed}`; goals hold `{title, description, targetDate,
progress, linkedTaskIds}`.

### 2.3 Indexing & query strategy

- Dashboard "today" query: `tasks where dueAt in [startOfDay, endOfDay] and status != done`
  → composite index on `(status, dueAt)`.
- Reminders due: `reminders where status == scheduled and triggerAt <= now`.
- Events for range: `eventLinks where start >= rangeStart and start <= rangeEnd`.
- Composite indexes declared in `firestore.indexes.json` (version-controlled).

### 2.4 Security rules (shape)

```
match /users/{uid}/{document=**} {
  allow read, write: if request.auth != null && request.auth.uid == uid;
}
match /users/{uid}/integrations/{provider} {
  allow read, write: if false;   // server-only (Cloud Functions via Admin SDK)
}
```

---

## 3. Flutter Folder Structure

Feature-first, with a shared `core/`. Each feature is a vertical slice (data/domain/presentation).

```
lib/
├─ main.dart
├─ app/
│  ├─ app.dart                 // MaterialApp.router, theme, providerScope
│  ├─ router.dart              // go_router config
│  └─ theme/
├─ core/
│  ├─ result/                  // Result<T>, Failure types
│  ├─ error/                   // exceptions → failure mapping
│  ├─ network/                 // Google API client, auth interceptor
│  ├─ usecase/                 // UseCase base types, Command/Query base
│  ├─ utils/                   // date, rrule, id helpers
│  ├─ constants/
│  └─ providers/               // global providers (firebase, auth state)
├─ features/
│  ├─ auth/
│  │  ├─ data/                 // FirebaseAuthDataSource, AuthRepositoryImpl
│  │  ├─ domain/               // AuthRepository, entities, usecases
│  │  └─ presentation/         // sign-in screen, controllers
│  ├─ calendar/
│  │  ├─ data/                 // GoogleCalendarDataSource, mappers, repo impl
│  │  ├─ domain/               // CalendarService contract, CalendarEvent, commands
│  │  └─ presentation/         // calendar screen, event editor, controllers
│  ├─ tasks/
│  │  ├─ data/  domain/  presentation/
│  ├─ reminders/
│  │  ├─ data/  domain/  presentation/
│  ├─ documents/
│  │  ├─ data/  domain/  presentation/
│  ├─ home/                    // dashboard (aggregates other features' read models)
│  │  └─ presentation/
│  └─ profile/
│     ├─ data/  domain/  presentation/
├─ services/                   // cross-cutting, AI-callable façades
│  ├─ calendar_service.dart    // re-exports domain contract + di
│  ├─ task_service.dart
│  ├─ reminder_service.dart
│  ├─ document_service.dart
│  └─ notification_service.dart
└─ shared/
   ├─ widgets/                 // reusable UI (buttons, cards, empty states)
   └─ models/                  // shared value objects

test/
├─ features/<feature>/...      // mirrors lib/
└─ helpers/                    // fakes, fixtures

firebase/
├─ firestore.rules
├─ firestore.indexes.json
└─ functions/                  // Cloud Functions (TypeScript)
```

Note: `services/` holds the **stable, AI-callable façade**. Internally it delegates to
feature domain contracts. This gives the future AI layer one import surface
(`services/…`) while features stay independently developed.

---

## 4. API Strategy

### 4.1 Authentication & OAuth

- **Firebase Auth** for identity (Google provider via `google_sign_in`).
- Request incremental Google OAuth scopes:
  - `https://www.googleapis.com/auth/calendar`
  - `https://www.googleapis.com/auth/drive.file` (only files Sophie creates/opens — least privilege)
  - `https://www.googleapis.com/auth/documents`
- **Incremental authorization**: request only the base profile scope at sign-in; request
  Calendar/Drive/Docs scopes lazily the first time a user touches that feature. Better
  consent UX and least-privilege.

### 4.2 Google API access pattern

- `googleapis` Dart package for typed Calendar/Drive/Docs clients.
- An `AuthenticatedClient` wraps the access token and auto-refreshes; a single
  `GoogleApiClientProvider` supplies it to all Google data sources.
- All Google calls live in **data sources only**; domain never imports `googleapis`.
- Mapping: Google DTO → domain entity via explicit `mappers/`. Never leak Google types up.

### 4.3 Token handling (decision needed — see Open Questions)

Two viable models:
- **(A) Client-side**: tokens in `flutter_secure_storage`, app calls Google directly.
  Simpler, fewer moving parts, works offline. Risk: token lives on device.
- **(B) Server-brokered**: refresh token held server-side in Cloud Functions; app gets
  short-lived access tokens. More secure, enables server-side sync/webhooks, more infra.

**Recommendation: start with (A) for MVP velocity, design the `TokenStore` interface so we
can swap to (B) without touching feature code.** Calendar push-notifications (webhooks)
will require some (B) infrastructure later regardless.

### 4.4 Sync strategy

- **Calendar**: pull on screen open + manual refresh for MVP. Phase 2: Google push
  notifications → Cloud Function → Firestore mirror update → app listens to Firestore.
- **Docs/Drive**: link-based. Sophie stores the file link/metadata; editing opens an
  in-app editor that reads/writes via the Docs API; heavy editing can deep-link to Google
  Docs. (MVP editing scope is a decision — see Open Questions.)
- **Conflict policy**: Google wins for Google-owned data; `syncState: conflict` flags
  divergence for user resolution rather than silent overwrite.

### 4.5 Notifications

- `flutter_local_notifications` + `timezone` for scheduled, timezone-correct reminders.
- `NotificationService` is the AI-callable façade: `schedule(ReminderCommand)`,
  `cancel(id)`, `rescheduleAll()`.
- Reminder docs in Firestore are the durable source; on app start we reconcile scheduled
  OS notifications against Firestore (OS clears them on reboot/reinstall).

### 4.6 Error & Result contract

- Every service returns `Result<T> = Success<T> | Failure`.
- `Failure` is a sealed hierarchy: `NetworkFailure`, `AuthFailure`, `PermissionFailure`,
  `NotFoundFailure`, `ValidationFailure`, `UnknownFailure` — each with a code + message.
- This is the structured-outcome contract the AI layer will consume.

---

## 5. Development Roadmap

Phased so the app is **useful at the end of every phase**, AI deferred to the end.

**Phase 0 — Foundations (scaffold)**
- Flutter project init, folder structure, lint rules, CI skeleton.
- `core/` building blocks: `Result`, `Failure`, `UseCase`, Command/Query bases.
- Firebase project, Firestore rules + indexes, Riverpod ProviderScope, go_router shell.
- *Exit:* app boots to an empty themed shell with bottom nav across 5 screens.

**Phase 1 — Authentication**
- Google Sign-In → Firebase Auth, auth state provider, route guards, profile bootstrap.
- *Exit:* user signs in/out; `users/{uid}` doc created; protected routes work.

**Phase 2 — Tasks (fully native, no Google dep)**
- `TaskService` contract + Firestore repo, CRUD UI, due dates, categories, complete.
- *Exit:* full task manager working offline-first. First end-to-end vertical slice.

**Phase 3 — Reminders + Local Notifications**
- `ReminderService`, `NotificationService`, scheduling, reconciliation on launch.
- *Exit:* reminders fire as local notifications; survive reboot via reconciliation.

**Phase 4 — Calendar Integration**
- OAuth incremental scope, `CalendarService` + Google data source, list/create/edit/delete,
  Firestore mirror.
- *Exit:* Google Calendar events visible and editable inside Sophie.

**Phase 5 — Documents (Drive/Docs)**
- `DocumentService`, list linked docs, create doc, basic edit, search.
- *Exit:* create/open/edit Google Docs from Sophie.

**Phase 6 — Home Dashboard**
- Aggregated read models: today's events + upcoming reminders + tasks due + quick-add.
- *Exit:* the "control center" screen the product promises.

**Phase 7 — Hardening (includes observability foundation)**
- Cloud Functions for token brokering/webhooks (if moving to model B), error states,
  empty states, tests to target coverage, store assets.
- **Observability instrumentation** (feeds the future admin dashboard — see §8):
  Firebase Crashlytics for crashes/non-fatals; a `TelemetryService` that records
  operation status (Calendar/Docs/Gmail) and OAuth status off the existing
  `Result/Failure` seam; per-user health doc. This ships *in the app*; the
  admin **UI** does not.
- *Exit:* MVP shippable, and emitting structured health/error data.

**Phase 8 — AI Layer (post-MVP, separate track)**
- `AiOrchestrator` maps NL intents → existing Command objects → existing services.
- No new business logic needed because the seam already exists.

**Phase 9 — Internal Admin Dashboard (post-MVP, DEPRIORITIZED)**
- Developer/admin-only console reading the Phase-7 telemetry to monitor app health,
  user sync status, OAuth status, API errors, failed reminders/doc edits, AI usage.
- **Not built before the mobile MVP ships. Not a consumer web app.** Full design,
  data flow, and safe-exposure model in **ADMIN_DASHBOARD.md**.

---

## 6. Resolved Decisions (locked 2026-06-04)

1. **Token model** → **Client-side, swappable.** Tokens in `flutter_secure_storage`; app
   calls Google directly. Build a `TokenStore` interface so a server-brokered model can be
   swapped in later without touching feature code.
2. **Docs editing depth** → **Lightweight + deep-link.** Create / basic-edit / search in
   app; heavy editing deep-links to the Google Docs app.
3. **Local DB** → **Firestore offline cache only** for MVP. No Drift/Hive yet; revisit if
   query needs outgrow it.
4. **Platform** → **iOS first.** Build and validate on iOS; add Android post-MVP. Keep all
   platform-specific code (notifications, OAuth redirect, signing) behind interfaces so the
   Android add is additive, not a rewrite.
5. **Riverpod** → **Code-gen (`riverpod_generator`).** Type-safe providers, less boilerplate.

---

## 6b. Engineering Standards Compliance (binding)

Adopted from the Sophie Engineering Standards. These are hard rules for all code:

- **One responsibility per file.** No UI + API + DB + logic in one file. Features are split
  `presentation / domain / data / widgets`.
- **Strict layer boundaries.** UI never calls APIs/Firestore or holds business logic.
  Domain never imports Flutter. Data holds no UI.
- **No duplicated logic** — shared widget / util / service / repository instead.
- **DI everywhere** — repositories/services receive their collaborators via constructor
  (Riverpod-provided), never `new` them internally → unit-testable.
- **Widgets ≤ ~200 lines**, else split (e.g. `CalendarScreen` → `EventCard`, `EventList`,
  `CalendarHeader`, `AddEventButton`, each its own file).
- **Functions do one thing**, descriptive names (`createEvent`, not `handleEverything`).
- **File header doc** on every major file: Purpose / Responsibilities / Dependencies.
  **Public service methods documented**: Inputs / Outputs / Side effects.
- **Design-before-code**: before each feature, state architecture impact, folder structure,
  new files, affected service interfaces, data-model changes — then implement after approval.

### Naming disambiguation — "Service" (resolved)

The word *Service* is used for two distinct roles in the standards; we disambiguate:

| Role | Name we use | Layer | Example |
|------|-------------|-------|---------|
| AI-callable façade (public action API) | **`*Service`** (abstract) + `*ServiceImpl` | Domain / Application | `CalendarService.createEvent()` |
| Raw external I/O (Google/Firebase comms) | **`*Gateway`** / `*DataSource` | Data | `GoogleCalendarGateway`, `FirestoreTaskStore` |

Dependency direction (matches the standards, never reversed):

```
Presentation → CalendarService (domain façade)
             → CalendarServiceImpl
             → CalendarRepository (domain)  → CalendarRepositoryImpl (data)
             → GoogleCalendarGateway / FirestoreStore (data, external comms)
```

This updates the §3 folder note: the top-level `services/` directory exposes the abstract
`*Service` façades (the AI-callable surface); raw comms live in each feature's `data/` as
`*Gateway`/`*DataSource`.

## 7. What I'll produce on approval (Step 5 onward)

- All domain entities + Command/Query value objects (serializable).
- All service contracts (`CalendarService`, `TaskService`, `ReminderService`,
  `DocumentService`, `NotificationService`) with doc comments framed as tool schemas.
- `Result`/`Failure` core.
- Then Phase 0 + Phase 1 scaffold and authentication.
```
