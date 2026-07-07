# Sophie Backend — Claude Proxy (deploy guide)

All Claude requests go through the **`claudeProxy`** Cloud Function. The mobile
app **never** holds the Anthropic API key — it authenticates with the signed-in
user's Firebase ID token, and the function adds the key server-side from Google
Secret Manager.

**Security properties**
- The Anthropic key lives only in **Secret Manager** (`ANTHROPIC_API_KEY`), never
  in the app binary or the repo. The client has no key at all (proxy-only).
- Every request is rejected unless it carries a **valid Firebase Auth** token.
- The function logs **nothing** sensitive — no prompts, responses, keys, or uids.
- It returns **only** Claude's response, or a generic safe error.

Files: [functions/index.js](functions/index.js) (`claudeProxy`),
[functions/package.json](functions/package.json). App config:
[lib/core/config/secrets.dart](lib/core/config/secrets.dart) (`claudeProxyUrl`).

## Prerequisites
- **Firebase Blaze (pay-as-you-go) plan** — Cloud Functions can't deploy on the
  free Spark plan. Firebase console → ⚙️ → Usage and billing → Modify plan.
- **Firebase CLI**: `npm install -g firebase-tools` (or `npx firebase-tools …`).
- Your **Anthropic API key** (`sk-ant-…`). Rotate the one shared earlier first —
  assume it's compromised.

---

## Setup (one time)

### 1. Firebase login
```bash
cd /Users/stevegwy/Project/StartUp/Sophie
firebase login          # opens a browser
firebase use sophie-c2bf3   # if not already the default project
cd functions && npm install && cd ..   # installs deps (incl. stripe)
```

### 2. Set the Anthropic secret
Stores the key in Secret Manager — paste the key when prompted:
```bash
firebase functions:secrets:set ANTHROPIC_API_KEY
```

### 3. Deploy the function
```bash
firebase deploy --only functions:claudeProxy
```
Deploy prints the URL, e.g.
`https://us-central1-sophie-c2bf3.cloudfunctions.net/claudeProxy`.
If your project id differs, put that URL in `secrets.dart`'s `claudeProxyUrl`, or
pass it at build time: `--dart-define=CLAUDE_PROXY_URL=https://…`.

### 4. Test the proxy
**a) Auth gate (no token → must be rejected):**
```bash
curl -i -X POST https://us-central1-sophie-c2bf3.cloudfunctions.net/claudeProxy \
  -H "content-type: application/json" -d '{}'
# Expect: HTTP/2 401  {"error":{"message":"Missing auth token"}}
```

**b) End-to-end (with a real Firebase user):** easiest is to just run the app,
sign in with Google, and send Sophie a chat message — a reply means the proxy is
working. To test with curl, grab a Firebase ID token for a test user (Firebase
console → Authentication, or via the SDK) and:
```bash
TOKEN="<firebase-id-token>"
curl -s -X POST https://us-central1-sophie-c2bf3.cloudfunctions.net/claudeProxy \
  -H "authorization: Bearer $TOKEN" \
  -H "content-type: application/json" \
  -d '{"model":"claude-opus-4-8","max_tokens":64,"messages":[{"role":"user","content":"Say hi in 3 words."}]}'
# Expect: Claude's JSON response with a "content" array.
```

**c) Confirm no key in the app:** `grep -r "sk-ant" lib/` returns nothing.

---

## How it works
1. App → `POST {claudeProxyUrl}` with `Authorization: Bearer <Firebase ID token>`
   and the Claude request body.
2. Function verifies the token (`admin.auth().verifyIdToken`) — rejects anyone
   not signed into Sophie.
3. Function calls Anthropic with the Secret-Manager key and returns the response
   verbatim. No sensitive logging.

## Optional: gate on subscription / cap cost
The function allows **any signed-in user**. To require a paid plan or cap usage,
add a check at the marked spot in [functions/index.js](functions/index.js):
read `users/{uid}.subscriptionTier` from Firestore and 402 if free, and/or keep a
per-user daily token counter. (The app also enforces this client-side.)

## Rotating the key
```bash
firebase functions:secrets:set ANTHROPIC_API_KEY   # paste the new key
firebase deploy --only functions:claudeProxy
```
