# Sophie Backend — Claude Proxy (deploy guide)

The app now calls Claude through **your** backend instead of asking each user for
an API key. The `claudeProxy` Cloud Function holds Sophie's Anthropic key as a
server secret, verifies the caller's Firebase Auth token, and forwards to Claude.

Files: [functions/index.js](functions/index.js), [firebase.json](firebase.json),
[.firebaserc](.firebaserc). App config: [lib/core/config/app_config.dart](lib/core/config/app_config.dart).

---

## Prerequisites
- **Firebase Blaze (pay-as-you-go) plan** — Cloud Functions cannot deploy on the
  free Spark plan. Upgrade at: Firebase console → ⚙️ → Usage and billing → Modify plan.
  (Blaze has a generous free tier; you only pay past it.)
- **Firebase CLI**. The Homebrew one errored on Node 23 here — easiest is:
  `npm install -g firebase-tools` (or run everything via `npx firebase-tools ...`).
- Your **Anthropic API key** (the Sophie/company key, `sk-ant-…`).

## Deploy (one time)
```bash
cd /Users/stevegwy/Project/StartUp/Sophie

# 1. Log in (opens a browser)
firebase login

# 2. Store the company Anthropic key as a secret (paste when prompted)
firebase functions:secrets:set ANTHROPIC_API_KEY

# 3. Deploy the function
firebase deploy --only functions
```
Deploy prints a URL like:
`https://claudeproxy-xxxxxxxx-uc.a.run.app`  (or the classic
`https://us-central1-sophie-c2bf3.cloudfunctions.net/claudeProxy`).

## Point the app at it
Copy that URL into [lib/core/config/app_config.dart](lib/core/config/app_config.dart)
(`claudeProxyUrl`), **or** pass it at build time without editing code:
```bash
flutter run --dart-define=CLAUDE_PROXY_URL=https://<your-deploy-url>
```
Then any signed-in Sophie user can use the assistant — no key needed.

---

## How it works
1. App → `POST {claudeProxyUrl}` with `Authorization: Bearer <Firebase ID token>`
   and the Claude request body.
2. Function verifies the token (`admin.auth().verifyIdToken`) — rejects anyone
   not signed into Sophie.
3. Function calls Anthropic with the server-held `ANTHROPIC_API_KEY` and returns
   the response.

## Subscriptions / abuse control (next steps)
The function currently allows **any signed-in user**. To gate on a paid
subscription, add a check in [functions/index.js](functions/index.js) at the
marked `TODO(subscription)`:
- **Custom claim**: set `subscriptionActive` on the user, check `decoded.subscriptionActive`.
- **Firestore**: read `users/{uid}` and require an `entitled`/`plan` field.
- Wire that flag from App Store / Play subscriptions (e.g. RevenueCat webhooks).
Also consider a per-user **rate/usage cap** (Firestore counter) to bound cost,
since every message is a billed Claude call.

## Rotating the key
`firebase functions:secrets:set ANTHROPIC_API_KEY` again, then redeploy.
