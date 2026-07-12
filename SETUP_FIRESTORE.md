# Firestore setup — shared app metrics

Sophie now writes two things to Cloud Firestore so the **Developer · Debug → App metrics · all users** panel can show **total registered users** and **Claude token usage by day / week / month / year**:

| Collection | Doc id | Fields | Written when |
|---|---|---|---|
| `users` | `{uid}` | `email`, `displayName`, `createdAt`, `lastSeen` | sign-in + each app launch |
| `users/{uid}/goals` | `{goalId}` | goal title, why, target date, milestones, next actions | user adds/plans a goal |
| `globalStats` | `summary` | `totalUsers` | first time a user is seen |
| `globalUsage` | `YYYY-MM-DD` | `requests`, `inputTokens`, `outputTokens`, `costUsdMicros`, `newUsers` | each Claude call + new sign-up |

No user content is ever stored — only an email for the registry and aggregate
token counts. The developer panel reads only the **aggregate** docs
(`globalStats/summary` + `globalUsage`); it never lists the `users` collection,
because the rules below (correctly) forbid one user from reading another's data.

## One-time enable (you do this in the Firebase console)

1. Go to <https://console.firebase.google.com> → project **sophie-c2bf3**.
2. **Build → Firestore Database → Create database**.
3. Pick a location (e.g. `us-central1`) — this is permanent.
4. Start in **production mode** (we set explicit rules below — don't use open test mode).

## Security rules

Paste this in **Firestore → Rules** and **Publish**. It lets any signed-in user
update their own registry doc and bump the global counters (the MVP "client
writes" model), while blocking everyone who isn't signed in:

```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {

    // A user may read/write only their own registry doc AND everything under it
    // (e.g. their goals at users/{uid}/goals/*). The {document=**} recursive
    // wildcard is required — rules do NOT cascade to subcollections without it.
    match /users/{uid}/{document=**} {
      allow read, write: if request.auth != null && request.auth.uid == uid;
    }

    // Any signed-in user may read and increment the global usage counters.
    match /globalUsage/{day} {
      allow read, write: if request.auth != null;
    }

    // Aggregate user counters (no PII) — readable/incrementable by signed-in users.
    match /globalStats/{doc} {
      allow read, write: if request.auth != null;
    }
  }
}
```

> **Trust note (by design):** because clients write the counters directly, a
> determined signed-in user could inflate `globalUsage`. That's the accepted
> trade-off for shipping now without a backend. When the `claudeProxy` Cloud
> Function is deployed, move the `globalUsage` increment server-side and tighten
> the rule to `allow write: if false;` (clients read-only).

## Indexes

None needed. Both queries are single-field:
- `users` count + `where('createdAt' >= start)` count
- `globalUsage` `where('date' >= 'YYYY-MM-DD')`

If Firestore prompts to create an index from a console link, you can — but the
current queries shouldn't require one.

## Verifying

1. Enable Firestore + publish rules (above).
2. Open the app, sign in → a `users/{uid}` doc appears.
3. Send Sophie a message → today's `globalUsage/YYYY-MM-DD` doc appears and grows.
4. **Profile → long-press header → App metrics · all users** → toggle Day/Week/Month/Year.

Until Firestore is enabled the panel shows *"Firestore — Unavailable; enable it
in console"* and the app keeps working normally (writes are best-effort).

## "Total registered users" counts forward from now

`globalStats/summary.totalUsers` is a distributed counter — it only increments
the **first time** each user signs in *after* this counter existed. Any account
already in `users/` from earlier testing won't be counted retroactively. To seed
it to the real number:

- In **Firestore → Data**, create collection `globalStats`, doc `summary`, field
  `totalUsers` (number) = the current count of docs in `users/`. (For a fresh app
  that's usually `1`.) New sign-ups increment it from there.
- Or just delete the stale `users/{uid}` doc — next launch re-creates it as a new
  user and increments the counter.
