# Credit-card subscriptions — Stripe setup

Sophie's Pro/Max subscriptions can be sold by **credit card via Stripe Checkout**
(a hosted web page). The app opens the checkout URL; Stripe handles the card; a
webhook flips the user to Pro/Max in Firestore.

> **App Store note:** charging cards for in-app digital goods must use an
> **external web checkout link** (allowed for US apps since the April 2025 Epic
> v. Apple injunction). Do **not** collect card details inside the app UI for
> digital subscriptions — that risks rejection. This setup uses the compliant
> external-link model.

Until this is configured, the paywall uses a **dev mock** (grants the tier
locally) so it stays testable. Flip it on with `STRIPE_ENABLED=true` once
deployed (see step 5).

## What's already built
- App: paywall → `createCheckoutSession` → opens Stripe Checkout; entitlement is
  read from Firestore `users/{uid}.subscriptionTier`.
- Backend (`functions/index.js`): `createCheckoutSession` + `stripeWebhook`.

## Steps

### 1. Stripe account + products
1. Create a Stripe account → **Developers → API keys** (use **test mode** first).
2. **Products** → create three recurring prices:
   - Pro — $10/month → copy its **price id** (`price_...`).
   - Max — $20/month → copy its **price id**.
   - Unlimited — $40/month → copy its **price id**.

### 2. Deploy the functions (needs Firebase Blaze plan)
```
cd functions && npm install        # pulls in the stripe package
firebase functions:secrets:set STRIPE_SECRET_KEY      # paste sk_test_...
firebase functions:secrets:set STRIPE_WEBHOOK_SECRET  # paste after step 3
firebase deploy --only functions
```
Set the non-secret params (Firebase console → Functions → each function →
Variables, or a `functions/.env`):
```
STRIPE_PRICE_PRO=price_xxx
STRIPE_PRICE_MAX=price_yyy
STRIPE_PRICE_UNLIMITED=price_zzz
CHECKOUT_SUCCESS_URL=https://sophie-c2bf3.web.app/ok   # any page you control
CHECKOUT_CANCEL_URL=https://sophie-c2bf3.web.app/cancel
```

### 3. Configure the webhook
1. Stripe **Developers → Webhooks → Add endpoint**:
   `https://us-central1-sophie-c2bf3.cloudfunctions.net/stripeWebhook`
2. Send these events: `checkout.session.completed`,
   `customer.subscription.deleted`.
3. Copy the **Signing secret** (`whsec_...`) → set it as `STRIPE_WEBHOOK_SECRET`
   (step 2) and redeploy.

### 4. Firestore rules
The webhook writes `users/{uid}` via the Admin SDK (bypasses rules). Clients only
**read** their own doc — already covered by the `users/{uid}` rule in
`SETUP_FIRESTORE.md`. Clients must NOT be able to write `subscriptionTier`
themselves; the existing own-doc rule is fine since real grants come from the
server.

### 5. Turn it on in the app
Run with the flag (or set `stripeEnabled = true` in `secrets.dart`):
```
flutter run --dart-define=STRIPE_ENABLED=true
```
Now the paywall opens real Stripe Checkout instead of the mock.

## Testing
- Use Stripe **test mode** + test card `4242 4242 4242 4242`, any future expiry/CVC.
- After paying, the webhook writes the tier; the app re-reads it from Firestore
  (reopen the paywall / Profile, or relaunch, to refresh).

## Going live
- Switch to live API keys + a live webhook secret, redeploy.
- Add a **Manage subscription** link (Stripe Billing Customer Portal) so users can
  cancel/update cards — a small follow-up (`billingPortal.sessions.create`).
