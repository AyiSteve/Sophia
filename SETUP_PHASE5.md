# Phase 5 — Server-side enrichment + push notifications

This makes Sophie **understand captures even when the app is closed** (e.g. a link
shared via the Share Extension) and **notify you** when she's done. I've written
all the code; you deploy it and do the one-time Apple push setup.

## What I built
- **`enrichItem`** Cloud Function ([functions/index.js](functions/index.js)) —
  a Firestore trigger on `users/{uid}/items/{itemId}`. On capture it reads the
  item (web_fetch for links), summarizes + tags + connects it to your Plans,
  suggests actions, writes the result back, and sends a push. Reuses the existing
  `ANTHROPIC_API_KEY` secret — **no new secret needed.**
- **Client push registration** ([notifications_service.dart](lib/features/notifications/data/notifications_service.dart))
  — asks permission, stores the device's FCM token under the user.
- **Feature flag** [`kServerSideEnrichment`](lib/core/config/feature_flags.dart)
  — flip to `true` after deploy so the app stops enriching on-device and relies
  on the server (no double work/cost).

---

## Step 1 — Deploy the function (works immediately, no push yet)
```bash
export PATH="/opt/homebrew/bin:$HOME/.npm-global/bin:$PATH"
cd /Users/stevegwy/Project/StartUp/Sophie
firebase deploy --only functions:enrichItem
```
That's it — server-side enrichment is now live. Capture a link (even with the app
closed) and within a few seconds the item in Firestore gets a summary/tags/links.
(Push won't fire yet until Step 2.)

## Step 2 — Enable push (Apple setup, one-time ~10 min)
1. **APNs key** — [developer.apple.com](https://developer.apple.com/account/resources/authkeys/list)
   → Keys → **＋** → check **Apple Push Notifications service (APNs)** → Continue →
   Register → **Download the `.p8`** and note the **Key ID** + your **Team ID**
   (B377H3FBHJ).
2. **Firebase** → Project settings → **Cloud Messaging** → *Apple app
   configuration* → **APNs Authentication Key** → upload the `.p8` + Key ID + Team ID.
3. **Xcode** (`ios/Runner.xcworkspace`) → **Runner** target → *Signing &
   Capabilities* → **＋ Capability**:
   - **Push Notifications**
   - **Background Modes** → check **Remote notifications**
4. **Pods** — the plugin needs a pod install:
   ```bash
   cd ios && LANG=en_US.UTF-8 pod install && cd ..
   ```
5. **Rebuild** the app (`flutter build ipa`, bump the build number).

## Step 3 — Flip to server enrichment
In [lib/core/config/feature_flags.dart](lib/core/config/feature_flags.dart):
```dart
const bool kServerSideEnrichment = true;
```
Rebuild. Now the app defers all enrichment to the server (which also handles
app-closed captures) and just displays results + gets pushes.

---

## Test
- **Share a link → close the app.** Within seconds it should be enriched in
  Firestore, and (after Step 2) a push arrives: *"Sophie saved: … · filed under
  … · 2 actions"*.
- Push only works on a **real device** (not the simulator) with APNs configured.

## Notes
- The function skips file/image items (no server-side vision yet) — those still
  enrich on-device / can be added later with Claude vision.
- Cost is controlled by the same Anthropic account; consider a per-user daily cap
  server-side if volume grows.
- Not deploying Step 2 is fine — enrichment (Step 1) works without push.
