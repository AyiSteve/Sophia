# Sophie

An AI life‑management app (Flutter, iOS‑first). Sophie is "the place where everything
important in your life naturally ends up" — she manages your Google Calendar, Gmail,
Docs, Sheets, Tasks and Drive, captures anything you share to her, understands it,
connects it to your plans, and follows through (reminders, actions). The AI is Claude,
served through a Firebase Cloud Function so end users never need an API key.

---

## Prerequisites

| Tool | Version | Notes |
|---|---|---|
| **Flutter** | 3.24.3 (stable) | `flutter --version` — Dart 3.5.3 |
| **Xcode** | 16+ | iOS builds + signing |
| **CocoaPods** | latest | `sudo gem install cocoapods` |
| **Node.js** | 20 | only for the `functions/` backend |
| **Firebase CLI** | latest | `npm i -g firebase-tools` (backend deploys) |

You also need to be added to the **Firebase project** (`sophie-c2bf3`) and the **Apple
Developer team** (for device builds). Ask Steven for access.

---

## First‑time setup

```bash
git clone git@github.com:AyiSteve/Sophia.git
cd Sophia
flutter pub get
```

### Secret / config files (NOT in git — get them from the team)

These are gitignored because they hold keys/identifiers. Copy or obtain each:

| File | How to get it |
|---|---|
| `lib/core/config/secrets.dart` | `cp lib/core/config/secrets.example.dart lib/core/config/secrets.dart`, then fill in values (see [SETUP_BACKEND.md](SETUP_BACKEND.md)) |
| `ios/Runner/GoogleService-Info.plist` | Firebase console → iOS app → download, or ask the team |
| `lib/firebase_options.dart` | `flutterfire configure` (or ask the team) |

### iOS

```bash
cd ios && LANG=en_US.UTF-8 pod install && cd ..
```

### Run

```bash
flutter run                 # pick a booted simulator or device
# or open ios/Runner.xcworkspace in Xcode to run/sign
```

---

## Backend (Cloud Functions)

The Claude proxy, Stripe billing, and server‑side LifeItem enrichment live in
[`functions/`](functions/) (Node 20). The Anthropic key is a Secret Manager secret —
never in the client.

```bash
cd functions && npm install
firebase deploy --only functions            # deploy all
firebase functions:log --only enrichItem    # tail a function
```

See [SETUP_BACKEND.md](SETUP_BACKEND.md) for secrets/params.

---

## Project layout

```
lib/
  app/            App shell, theme (sky.dart), routing
  core/           Cross‑cutting: google/, notifications/, result/, secure/, config/
  features/       One folder per feature (data / domain / presentation)
    ai/           Assistant orchestrator + Claude client + tool definitions
    lifeitem/     The universal capture → enrich → act spine
    calendar, gmail, documents, sheets, tasks, reminders, chat, …
functions/        Firebase Cloud Functions (backend)
ios/              iOS project + Share Extension
*.md              Architecture + setup docs (see below)
```

**Conventions:** Riverpod for state, `Result<T>` (Success/Err) for fallible calls,
Command objects for mutations, a service/gateway seam over each Google API. Read a
neighbouring feature before adding one — they all follow the same shape.

### Docs
- [ARCHITECTURE.md](ARCHITECTURE.md) — overall architecture
- [LIFEITEM_ARCHITECTURE.md](LIFEITEM_ARCHITECTURE.md) — the LifeItem spine + roadmap
- [SETUP_BACKEND.md](SETUP_BACKEND.md) · [SETUP_GOOGLE.md](SETUP_GOOGLE.md) ·
  [SETUP_FIRESTORE.md](SETUP_FIRESTORE.md) · [SETUP_SHARE_EXTENSION.md](SETUP_SHARE_EXTENSION.md) ·
  [SETUP_STRIPE.md](SETUP_STRIPE.md) · [SETUP_STORAGE.md](SETUP_STORAGE.md) ·
  [SETUP_PHASE5.md](SETUP_PHASE5.md) · [SECURITY.md](SECURITY.md)

---

## Workflow (branching)

`main` is the source of truth. **Don't commit directly to `main`** — work on your own
branch and open a Pull Request.

```bash
git checkout main && git pull
git checkout steven        # your branch (or: jackie)
# …work, commit…
git push -u origin steven
# open a PR into main on GitHub
```

Per‑person branches already created: **`steven`**, **`jackie`**.

---

## Handy commands

```bash
flutter analyze lib          # static analysis (keep it clean)
flutter test                 # unit/widget tests
flutter build ipa            # release archive → build/ios/ipa
```

Bump `version:` in `pubspec.yaml` (the `+N` build number) before every TestFlight upload.
