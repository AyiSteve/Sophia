/**
 * Sophie backend — Claude proxy.
 *
 * Holds Sophie's own Anthropic API key (as a Cloud Functions secret) and proxies
 * the Claude Messages API on behalf of signed-in users, so end users never need
 * to supply their own key. Only authenticated Sophie users may call it.
 */
const {onRequest} = require("firebase-functions/v2/https");
const {defineSecret, defineString} = require("firebase-functions/params");
const logger = require("firebase-functions/logger");
const admin = require("firebase-admin");
const Stripe = require("stripe");

admin.initializeApp();

// Set with: firebase functions:secrets:set ANTHROPIC_API_KEY
const ANTHROPIC_API_KEY = defineSecret("ANTHROPIC_API_KEY");
const ANTHROPIC_URL = "https://api.anthropic.com/v1/messages";

exports.claudeProxy = onRequest(
    {
      secrets: [ANTHROPIC_API_KEY],
      region: "us-central1",
      timeoutSeconds: 120,
      memory: "256MiB",
      cors: false,
    },
    async (req, res) => {
      if (req.method !== "POST") {
        res.status(405).json({error: {message: "Method not allowed"}});
        return;
      }

      // 1. Authenticate the caller via their Firebase ID token.
      const authz = req.get("Authorization") || "";
      const match = authz.match(/^Bearer (.+)$/);
      if (!match) {
        res.status(401).json({error: {message: "Missing auth token"}});
        return;
      }
      try {
        await admin.auth().verifyIdToken(match[1]);
      } catch (e) {
        res.status(401).json({error: {message: "Invalid auth token"}});
        return;
      }

      // 2. (Optional) entitlement gate. Layer your subscription check here —
      //    e.g. a Firestore users/{uid}.subscriptionTier check — before
      //    proceeding. For now any signed-in Sophie user is allowed.

      // 3. Forward to Anthropic using the server-held key.
      //    PRIVACY: we never log the prompt, the response, the key, or the uid —
      //    only pass the body straight through and return Claude's reply.
      try {
        const upstream = await fetch(ANTHROPIC_URL, {
          method: "POST",
          headers: {
            "content-type": "application/json",
            "x-api-key": ANTHROPIC_API_KEY.value(),
            "anthropic-version": "2023-06-01",
          },
          body: JSON.stringify(req.body || {}),
        });
        const text = await upstream.text();
        res
            .status(upstream.status)
            .set("content-type", "application/json")
            .send(text);
      } catch (e) {
        // Generic message only — no request/response details.
        logger.error("Upstream request failed");
        res.status(502).json({error: {message: "Upstream error"}});
      }
    },
);

// --- Stripe subscriptions (credit-card billing) --------------------------
// Set secrets:  firebase functions:secrets:set STRIPE_SECRET_KEY
//               firebase functions:secrets:set STRIPE_WEBHOOK_SECRET
// Set params (.env or console): STRIPE_PRICE_PRO, STRIPE_PRICE_MAX,
//               CHECKOUT_SUCCESS_URL, CHECKOUT_CANCEL_URL
const STRIPE_SECRET_KEY = defineSecret("STRIPE_SECRET_KEY");
const STRIPE_WEBHOOK_SECRET = defineSecret("STRIPE_WEBHOOK_SECRET");
const STRIPE_PRICE_PRO = defineString("STRIPE_PRICE_PRO");
const STRIPE_PRICE_MAX = defineString("STRIPE_PRICE_MAX");
const STRIPE_PRICE_UNLIMITED = defineString("STRIPE_PRICE_UNLIMITED");
const CHECKOUT_SUCCESS_URL =
    defineString("CHECKOUT_SUCCESS_URL", {default: "https://example.com/ok"});
const CHECKOUT_CANCEL_URL =
    defineString("CHECKOUT_CANCEL_URL", {default: "https://example.com/cancel"});

/** Creates a Stripe Checkout session for the signed-in user + chosen tier. */
exports.createCheckoutSession = onRequest(
    {secrets: [STRIPE_SECRET_KEY], region: "us-central1"},
    async (req, res) => {
      if (req.method !== "POST") {
        res.status(405).json({error: {message: "Method not allowed"}});
        return;
      }
      const authz = req.get("Authorization") || "";
      const match = authz.match(/^Bearer (.+)$/);
      if (!match) {
        res.status(401).json({error: {message: "Missing auth token"}});
        return;
      }
      let uid;
      try {
        uid = (await admin.auth().verifyIdToken(match[1])).uid;
      } catch (e) {
        res.status(401).json({error: {message: "Invalid auth token"}});
        return;
      }

      const tier = (req.body && req.body.tier) || "";
      const price = tier === "pro" ? STRIPE_PRICE_PRO.value() :
          tier === "max" ? STRIPE_PRICE_MAX.value() :
          tier === "unlimited" ? STRIPE_PRICE_UNLIMITED.value() : null;
      if (!price) {
        res.status(400).json({error: {message: "Invalid tier"}});
        return;
      }

      try {
        const stripe = Stripe(STRIPE_SECRET_KEY.value());
        const session = await stripe.checkout.sessions.create({
          mode: "subscription",
          line_items: [{price, quantity: 1}],
          client_reference_id: uid,
          metadata: {uid, tier},
          subscription_data: {metadata: {uid, tier}},
          success_url: CHECKOUT_SUCCESS_URL.value(),
          cancel_url: CHECKOUT_CANCEL_URL.value(),
        });
        res.json({url: session.url});
      } catch (e) {
        logger.error("createCheckoutSession error", e);
        res.status(502).json({error: {message: "Checkout error"}});
      }
    },
);

/** Stripe webhook: writes the user's tier to Firestore on payment events. */
exports.stripeWebhook = onRequest(
    {secrets: [STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET], region: "us-central1"},
    async (req, res) => {
      const stripe = Stripe(STRIPE_SECRET_KEY.value());
      let event;
      try {
        event = stripe.webhooks.constructEvent(
            req.rawBody,
            req.get("stripe-signature"),
            STRIPE_WEBHOOK_SECRET.value(),
        );
      } catch (e) {
        res.status(400).send(`Webhook Error: ${e.message}`);
        return;
      }

      const db = admin.firestore();
      try {
        if (event.type === "checkout.session.completed") {
          const s = event.data.object;
          const uid = s.client_reference_id || (s.metadata && s.metadata.uid);
          const tier = s.metadata && s.metadata.tier;
          if (uid && tier) {
            await db.collection("users").doc(uid).set({
              subscriptionTier: tier,
              subscriptionStatus: "active",
              stripeCustomerId: s.customer,
              stripeSubscriptionId: s.subscription,
            }, {merge: true});
          }
        } else if (event.type === "customer.subscription.deleted") {
          const sub = event.data.object;
          const uid = sub.metadata && sub.metadata.uid;
          if (uid) {
            await db.collection("users").doc(uid).set(
                {subscriptionTier: "none", subscriptionStatus: "canceled"},
                {merge: true});
          } else {
            const snap = await db.collection("users")
                .where("stripeCustomerId", "==", sub.customer).limit(1).get();
            if (!snap.empty) {
              await snap.docs[0].ref.set(
                  {subscriptionTier: "none", subscriptionStatus: "canceled"},
                  {merge: true});
            }
          }
        }
        res.json({received: true});
      } catch (e) {
        logger.error("stripeWebhook handler error", e);
        res.status(500).send("handler error");
      }
    },
);
