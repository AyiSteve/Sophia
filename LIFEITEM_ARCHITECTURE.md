# Sophie — LifeItem Architecture

> **Mission:** *"The place where everything important in your life naturally ends up."*
>
> This document evolves Sophie's existing foundation (Google Auth, Firebase, Firestore,
> AI orchestration, Cloud Functions, Calendar/Docs/Gmail/Drive/Tasks, Active Plans,
> memory) into a unified **LifeItem** model. **Nothing is rewritten or deleted.**
> Existing services are *repositioned* as infrastructure that serves LifeItems.

---

## 0. What already exists (the foundation we build on)

| Layer | Today | Becomes |
|---|---|---|
| Auth | Firebase + Google Sign-In, incremental scopes | unchanged |
| DB | Firestore: `users/{uid}/plans`, `/memory`, `globalStats`, `globalUsage` | + `users/{uid}/items` (LifeItems) |
| AI | `claudeProxy` Cloud Function; `AssistantOrchestrator` tool-loop; `web_search`/`web_fetch`; `SharedLinkProcessor` | + **Enrichment pipeline** (generalizes SharedLinkProcessor) |
| Integrations | Google gateways: Calendar, Gmail, Docs, Drive, Tasks (+ `Result`/Command seam) | **actuators** driven by LifeItems |
| Capture | Share Extension (`receive_sharing_intent`), Archive picker, chat attachments | **UniversalCapture** → LifeItem |
| Domain | `ActivePlan`/`PlanStep`, `Task`, `CalendarEvent`, `Document`, `EmailMessage`, `ArchiveItem`, `UserMemory` | all preserved; **LifeItem** references them |
| Nav | Today · Chat · Menu · Profile | Today · Inbox · Library · Plans · Profile (chat = supporting) |

**Design principle:** LifeItem is a *superset spine*, not a replacement. `ArchiveItem` becomes a *kind* of LifeItem; `ActivePlan` becomes a *Project* that LifeItems connect to; `SharedLinkProcessor` becomes the *link enricher*.

---

## 1. Updated system architecture

Five layers, preserving the current Riverpod + `Result`/Command structure:

```
┌─────────────────────────────────────────────────────────────┐
│ PRESENTATION  Today · Inbox · Library · Plans · Chat · Profile│
├─────────────────────────────────────────────────────────────┤
│ APPLICATION / ORCHESTRATION                                   │
│   • UniversalCapture   (any source → LifeItem, instant)       │
│   • EnrichmentPipeline (Understand → Connect → Act)  ← Claude  │
│   • AssistantOrchestrator (chat; now LifeItem-aware)          │
│   • ActionMaterializer (LifeItem → Task/Event/Doc/Email/Rem.) │
├─────────────────────────────────────────────────────────────┤
│ DOMAIN                                                        │
│   • LifeItem (spine)  • LifeArea  • Project(=ActivePlan)      │
│   • Task · CalendarEvent · Document · EmailMessage · Memory   │
├─────────────────────────────────────────────────────────────┤
│ DATA / SERVICES                                               │
│   • LifeItemRepository (Firestore users/{uid}/items)          │
│   • Google gateways (Calendar/Gmail/Docs/Drive/Tasks)         │
│   • claudeProxy · location · storage                          │
├─────────────────────────────────────────────────────────────┤
│ BACKEND (Cloud Functions)                                     │
│   • claudeProxy (exists)                                       │
│   • enrichItem  (Firestore onCreate trigger — Phase 5)        │
│   • emailIngest (forward-to-Sophie address — Phase 5)         │
└─────────────────────────────────────────────────────────────┘
```

**The lifecycle every piece of information flows through** (mirrors the vision):

```
CAPTURE ──► [LifeItem: captured] ──► UNDERSTAND ──► CONNECT ──► ACT
 (instant)                          (AI summary,   (link to    (suggest/
                                     kind, tags,    Plans,      create tasks,
                                     people,        Areas,      events, docs,
                                     dates,         Projects)   emails, reminders)
                                     locations)
```

Capture is **synchronous + non-blocking**; Understand/Connect/Act run **asynchronously** so the app never stalls and captures-while-closed still work (Phase 5 server-side).

---

## 2. Revised domain model

LifeItem is the universal object. Existing entities are **kept** and related to it.

```
                     ┌────────────┐
        many ────────│  LifeItem  │──────── many
       ┌──────────── └─────┬──────┘ ────────────┐
       │            │      │      │              │
   LifeArea      Project  People Location   SuggestedAction
  (Health,     (=ActivePlan; (extracted)          │ approve
   Career,      "Japan Trip")                      ▼
   Family…)          │                    Task / CalendarEvent /
                     │ steps               Document / Email / Reminder
                  PlanStep                 (existing services; each
                                            carries lifeItemId backlink)
```

- **LifeArea** — broad, stable life domains (Health, Career, Family, Travel, Finance, Home, School). A small fixed+extensible set. LifeItems tag to these.
- **Project** — a specific effort with a timeline. **`ActivePlan` IS a Project** (rename-free: we treat plans as projects; optionally alias later). LifeItems *connect* to Projects; a Project shows its connected LifeItems.
- **Task / CalendarEvent / Document / EmailMessage / UserMemory** — unchanged entities; created *from* LifeItems and carrying a `lifeItemId` backlink so the graph is bidirectional.
- **ArchiveItem** — becomes the *file payload* of an image/pdf/video LifeItem (LifeItem references the stored file). Archive keeps working during migration.

Relationships are stored as **ID arrays on the LifeItem** (denormalized for cheap reads), with optional backlinks on the target objects.

---

## 3. LifeItem schema

Firestore path: **`users/{uid}/items/{itemId}`** (covered by the existing `users/{uid}/{document=**}` rule).

```jsonc
{
  "id": "li_...",
  "kind": "link | video | product | note | pdf | image | screenshot |
           voice | email | event | document | recipe | article | place",
  "status": "captured | enriching | enriched | needs_review | filed | archived",

  // — Capture —
  "source": "share_extension | paste | upload | camera | voice |
             email_forward | in_app | chat",
  "sourceUrl": "https://…",            // original link, if any
  "title": "…",                        // AI or source-derived
  "rawContent": "caption / text / transcript / extracted text",
  "attachments": [ { "driveFileId": "…", "storagePath": "…", "mime": "…" } ],

  // — Understand (AI) —
  "summary": "2–4 sentence AI summary",
  "keyPoints": ["…"],
  "tags": ["singapore", "itinerary"],
  "people": ["Mei"],
  "locations": ["Singapore"],
  "dates": [ { "iso": "2026-08-14", "label": "trip start" } ],
  "sentiment": null,
  "embedding": [ /* float[] — Phase 5 semantic search */ ],

  // — Connect —
  "lifeAreas": ["travel"],
  "projectIds": ["plan_123"],          // ActivePlan ids
  "goalIds": [],                       // reserved
  "relatedItemIds": ["li_…"],          // AI-linked siblings

  // — Act —
  "suggestedActions": [
    { "type": "task|event|doc|email|reminder",
      "label": "Book Universal Studios tickets",
      "payload": { /* fields for the target service */ },
      "status": "suggested | accepted | dismissed | done",
      "createdRefId": null }           // filled once materialized
  ],

  // — Meta —
  "pinned": false,
  "capturedAt": "…", "createdAt": "…", "updatedAt": "…"
}
```

**Notes**
- `kind`/`status` are enums (Dart), tolerant on parse (default fallbacks), matching the existing entity style.
- Files stay where they already live (Drive / local archive dir); LifeItem just references them (`attachments`).
- `embedding` is written only in Phase 5; earlier phases connect via AI + tags.

---

## 4. Firestore migration strategy (non-destructive)

**Golden rule: additive only. Existing collections are never dropped; every existing feature keeps working at every step.**

1. **New collection** `users/{uid}/items` is created lazily on first capture. No schema change to `plans`, `memory`, `globalUsage`, etc.
2. **Dual-write, not cutover.** New captures create LifeItems. Existing Archive/Saved-Links keep functioning; the Share Extension is *re-pointed* to also create a LifeItem (Phase 1) while the archive file store still holds the bytes.
3. **Backlinks added over time.** When a Task/Event/Doc is created from a LifeItem, we add `lifeItemId` to it — new writes only; old records are untouched and simply have no backlink.
4. **Optional lazy backfill.** A one-time (idempotent, resumable) migration can read the existing archive index → create LifeItems referencing those files. Gated behind a flag; reversible (delete the `items` docs). Not required for the app to function.
5. **Indexes.** Add composite indexes: `items` by `status` + `createdAt`, by `lifeAreas` (array-contains) + `createdAt`, by `projectIds` (array-contains). Rules unchanged (recursive user-owned wildcard already covers it).
6. **Rollback.** Because it's additive, rollback = stop writing/reading `items` and hide the new surfaces; existing app is unaffected.

---

## 5. Updated navigation hierarchy

Evolve away from chat-first (Today already replaced Home). Proposed top level:

| Tab | Purpose |
|---|---|
| **Today** | Today's Focus + Recommended Next Actions (from LifeItems) + a strip of Recent Captures |
| **Inbox** | Freshly captured LifeItems awaiting review — triage: confirm connections & accept/dismiss suggested actions |
| **Library** | Everything, searchable/filterable by Life Area · Project · tag · kind. (Google apps become *filtered views/tools* reachable here, replacing the "Menu" grab-bag) |
| **Plans** | Projects (ActivePlans) — each now shows its connected LifeItems |
| **Profile** | account, Sophie's access, what Sophie knows |

- **Chat (Sophie)** stays reachable everywhere (floating capture/ask button + per-item chat) but is no longer a primary tab — it's a *supporting tool*.
- **Global capture**: a persistent **"＋ / Send to Sophie"** affordance + the iOS Share Sheet are the universal front door.

Migration: keep the current tabs working; introduce **Inbox** and **Library** behind the scenes first, then promote them once populated.

---

## 6. Universal Capture architecture

One entry point, many sources:

```
Share Extension ─┐
Paste / URL      ├─► CaptureService.capture(RawCapture) ─► LifeItem{status: captured}
Photo / Camera   │        (normalizes source → kind hint)        │
File / PDF       │                                               ▼
Voice memo       │                                     enqueue Enrichment
Email forward ───┘                                     (local now / server Ph.5)
```

- `RawCapture { source, kindHint, url?, text?, fileRef?, mime? }` → `CaptureService` writes a LifeItem immediately (instant UX, "Saved to Sophie") and schedules enrichment.
- **Reuse what exists:** `share_receiver.dart` is re-pointed from *archive/doc* to `CaptureService`; the Archive picker and chat attachments also route through it. The `receive_sharing_intent` plumbing is unchanged.
- **Voice**: record → transcribe (Claude/Whisper) → `rawContent`.
- **Email forward** (Phase 5): a Sophie forwarding address → `emailIngest` Cloud Function → LifeItem.
- Capture never blocks on AI; enrichment fills in summary/connections after.

---

## 7. AI processing pipeline (Capture → Understand → Connect → Act)

Generalizes the existing `SharedLinkProcessor` into a reusable **EnrichmentPipeline**.

**Input:** a LifeItem (raw). **Context provided to Claude:** the user's Life Areas, active Projects (Plans), known people, and recent items — so connection is grounded.

**Single structured-output call** (JSON schema, `strict`), cheap model (Haiku) for triage, Opus for deep items:

```jsonc
// Claude returns:
{
  "kind": "video",
  "title": "Singapore step-by-step travel guide",
  "summary": "…", "keyPoints": ["…"],
  "tags": ["singapore","itinerary"], "people": [], "locations": ["Singapore"],
  "dates": [],
  "lifeAreas": ["travel"],
  "projectMatches": [ { "projectId": "plan_123", "confidence": 0.86 } ],
  "suggestedActions": [
    { "type": "task", "label": "Book Universal Studios", "payload": {…} }
  ]
}
```

- **Understand** → fills summary/kind/tags/entities.
- **Connect** → `projectMatches`/`lifeAreas`; **auto-link ≥ threshold**, else surface in **Inbox** for one-tap confirm. Uses `web_fetch` for links (already built), transcript for video (best-effort), OCR/vision for images (Claude vision, already used for chat images).
- **Act** → `suggestedActions`; approved (or auto for safe ones) → **ActionMaterializer** calls the existing Command services.
- **Where it runs:**
  - *Phase 1–4:* client calls `claudeProxy` when the item is captured (app open) or on next app open (captured-while-closed).
  - *Phase 5:* `enrichItem` **Firestore `onCreate` trigger** enriches server-side — works app-closed, and can fire a **push notification** ("Filed your TikTok under *Japan Trip*, added 2 tasks"). This reuses the proxy's Anthropic key server-side.

---

## 8. Integration plan — existing services become actuators

No gateway rewrites. Each gains a thin `fromLifeItem`/backlink adapter; all calls still go through the current `Result`/Command seam.

| Service | Role in the new model | Backlink |
|---|---|---|
| **CalendarService** | materialize a `suggestedAction:event` (or date-bearing item) into a Google Calendar event | event.description carries `lifeItemId` |
| **TaskService** (Google Tasks) | materialize `suggestedAction:task`; also PlanStep tasks | task notes carry `lifeItemId` |
| **ReminderService** | schedule follow-up reminders for a LifeItem | reminder → `lifeItemId` |
| **DocumentService** (Docs) | per-item / per-project notes doc (generalizes "Sophie — Saved Links"); Drive stores attachments | doc named/linked by item |
| **GmailService** | *outbound*: draft emails from a LifeItem. *inbound*: emails become LifeItems (read/file or forward-to-Sophie) | draft references `lifeItemId` |
| **DriveService** | attachment storage for file LifeItems (already the archive-Drive path) | file id in `attachments` |

The **ActionMaterializer** is the single place that turns an accepted `suggestedAction` into a real object via these services and writes back `createdRefId` — keeping the connection graph consistent.

---

## 9. Incremental implementation roadmap

App stays fully functional at every phase; each phase is its own checkpoint branch.

- **Phase 0 — Checkpoint.** Commit all current work; branch `lifeitem-foundation`.
- **Phase 1 — LifeItem core (additive).** `LifeItem` entity + `LifeItemRepository` (Firestore) + `CaptureService`. Re-point Share Extension + Archive picker to create LifeItems (files still stored as today). Ship minimal **Inbox** + **Library** list. *No existing feature changes.*
- **Phase 2 — Understand.** `EnrichmentPipeline` (client → claudeProxy, structured output): summary, kind, tags, people, locations, dates. Generalize `SharedLinkProcessor` into it (links now become enriched LifeItems). Enriched cards in Library/Inbox.
- **Phase 3 — Connect.** Introduce **LifeArea** + treat **ActivePlan as Project**. AI connects items to Areas/Projects; Inbox triage to confirm; Library filters; Plans show connected items.
- **Phase 4 — Act.** `suggestedActions` → one-tap create Task/Event/Doc/Email/Reminder via existing services (+ backlinks). Today surfaces **Recommended Next Actions** from LifeItems.
- **Phase 5 — Server-side + proactive.** `enrichItem` Firestore trigger (works app-closed) + **push notifications**; `emailIngest` forwarding address; embeddings + semantic search/auto-link.
- **Phase 6 — Home evolution.** Promote Today/Inbox/Library/Plans; chat becomes supporting. Optional lazy backfill of legacy archive → LifeItems.

Each phase is independently shippable and reversible.

---

## 10. Risk analysis & migration strategy

| Risk | Likelihood | Mitigation |
|---|---|---|
| **Scope creep / "boil the ocean"** | High | Strict phasing; LifeItem is additive; each phase ships alone |
| **Enrichment token cost** (Claude per capture) | High | Haiku for triage, Opus only for deep items; batch; per-user daily cap (reuse `UsageGate`); server-side control in Ph.5 |
| **Captured-while-closed not enriched** | Med | Enrich on next app open (Ph.1–4); Firestore trigger (Ph.5) |
| **Data migration breakage** | Med | Dual-write / lazy; never drop collections; archive keeps working; backfill optional + reversible |
| **Firestore read cost as items grow** | Med | Pagination; bounded Today/Inbox queries; composite indexes |
| **Inbox pileup / user overwhelm** | Med | Auto-archive low-value; high-confidence auto-link; strong triage UX |
| **Wrong AI connections** | Med | Confidence thresholds; user confirms in Inbox; easy re-file/undo |
| **Vector/embedding complexity** | Low | Deferred to Ph.5; start with AI + tags |
| **iOS platform limits** (e.g., no SMS/iMessage access) | — | Don't design captures that Apple forbids; use Share Sheet + email ingest |

**Migration strategy summary:** checkpoint branch per phase → feature-flag new surfaces → dual-write → prove → promote. Legacy surfaces stay until the new path is proven. Everything is reversible because nothing is deleted.

---

## Immediate next step

Phase 0: **commit the current app + branch `lifeitem-foundation`**, then build the `LifeItem` entity + repository + `CaptureService` and re-point the Share Extension — the smallest change that makes "Send it to Sophie" real, with zero disruption to what exists.
