/**
 * Sophie backend — Claude proxy.
 *
 * Holds Sophie's own Anthropic API key (as a Cloud Functions secret) and proxies
 * the Claude Messages API on behalf of signed-in users, so end users never need
 * to supply their own key. Only authenticated Sophie users may call it.
 */
const {onRequest} = require("firebase-functions/v2/https");
const {onDocumentCreated} = require("firebase-functions/v2/firestore");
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

// --- LifeItem enrichment (server-side, runs even when the app is closed) ----
// Firestore trigger: when a LifeItem is captured, Sophie reads it (web_fetch for
// links), summarizes + tags + connects it to the user's plans, suggests actions,
// writes the result back, and sends a push notification. Reuses the Anthropic
// key from Secret Manager. PRIVACY: logs no content — only a generic error.
const LIFE_AREAS = [
  "travel", "career", "work", "health", "fitness", "family", "finance",
  "home", "school", "food", "shopping", "personal",
];

exports.enrichItem = onDocumentCreated(
    {
      document: "users/{uid}/items/{itemId}",
      secrets: [ANTHROPIC_API_KEY],
      region: "us-central1",
      timeoutSeconds: 300,
      memory: "512MiB",
    },
    async (event) => {
      const snap = event.data;
      if (!snap) return;
      const item = snap.data() || {};
      const {uid, itemId} = event.params;
      if (item.status !== "captured") return;
      const hasContent =
        (item.sourceUrl && String(item.sourceUrl).length > 0) ||
        (item.rawContent && String(item.rawContent).trim().length > 0);
      if (!hasContent) return; // files/images: no server-side vision here

      const db = admin.firestore();
      const ref = db.doc(`users/${uid}/items/${itemId}`);
      const now = () => new Date().toISOString();
      await ref.update({status: "enriching", updatedAt: now()});

      // Active plans → connection context.
      let plans = [];
      try {
        const ps = await db.collection(`users/${uid}/plans`).get();
        plans = ps.docs.map((d) => d.data())
            .filter((p) => p && p.status === "active")
            .map((p) => ({id: p.id, title: p.title}));
      } catch (e) { /* ignore */ }

      let parsed = null;
      try {
        parsed = await analyzeItem(item, plans, ANTHROPIC_API_KEY.value());
      } catch (e) {
        logger.error("enrichItem: analyze failed");
      }
      if (!parsed) {
        await ref.update({status: "needs_review", updatedAt: now()});
        return;
      }

      const strs = (v) => Array.isArray(v) ?
        v.map((e) => String(e).trim()).filter((s) => s.length) : [];
      const projectIds = (Array.isArray(parsed.projectMatches) ?
        parsed.projectMatches : [])
          .filter((m) => m && (m.confidence || 0) >= 0.6 && m.projectId)
          .map((m) => String(m.projectId));
      const actions = (Array.isArray(parsed.suggestedActions) ?
        parsed.suggestedActions : [])
          .filter((a) => a && a.type)
          .map((a) => ({
            type: String(a.type),
            label: String(a.label || ""),
            payload: (a.payload && typeof a.payload === "object") ? a.payload : {},
            status: "suggested",
          }));

      const update = {
        status: "enriched",
        kind: parsed.kind || item.kind,
        title: (parsed.title && String(parsed.title).trim()) || item.title,
        summary: (parsed.summary && String(parsed.summary).trim()) || null,
        keyPoints: strs(parsed.keyPoints),
        tags: strs(parsed.tags),
        people: strs(parsed.people),
        locations: strs(parsed.locations),
        lifeAreas: strs(parsed.lifeAreas).filter((a) => LIFE_AREAS.includes(a)),
        projectIds,
        suggestedActions: actions,
        updatedAt: now(),
      };
      await ref.update(update);

      // Push notification (best-effort; no-op if no token / APNs not set up).
      try {
        await notifyUser(db, uid, update, plans);
      } catch (e) { /* ignore push failures */ }
    },
);

/**
 * Calls the Anthropic Messages API to enrich one item, looping over web-tool
 * pause_turn rounds, and returns the parsed JSON (or null).
 * @param {object} item LifeItem data.
 * @param {Array} plans Active plans [{id,title}].
 * @param {string} apiKey Anthropic API key.
 * @return {Promise<object|null>} Parsed enrichment JSON.
 */
async function analyzeItem(item, plans, apiKey) {
  const projectList = plans
      .map((p) => `{"id":"${p.id}","title":${JSON.stringify(p.title)}}`)
      .join(",");
  const kinds = [
    "note", "link", "video", "product", "pdf", "image", "screenshot", "voice",
    "email", "event", "document", "recipe", "article", "place", "file",
  ].join("|");
  const system =
    "You are Sophie's enrichment engine. The user sent an item to save. Read it " +
    "(use web_fetch if a URL is given) and return ONLY a JSON object, no prose:\n" +
    `{"kind":"${kinds}","title":"short title","summary":"2-3 sentences",` +
    "\"keyPoints\":[\"up to 5 real takeaways\"],\"tags\":[\"3-6 lowercase tags\"]," +
    "\"people\":[],\"locations\":[]," +
    `"lifeAreas":[subset of ${JSON.stringify(LIFE_AREAS)}],` +
    "\"projectMatches\":[{\"projectId\":\"id\",\"confidence\":0..1}]," +
    "\"suggestedActions\":[{\"type\":\"task|event|reminder|doc\",\"label\":\"...\"," +
    "\"payload\":{\"title\":\"...\",\"dueInDays\":0,\"durationMin\":0,\"content\":\"\"}}]}\n" +
    `Active projects: [${projectList}]. Only match a project if truly related. ` +
    "Suggest 0-3 actions only if clearly useful. If a page can't be read (e.g. a " +
    "video needing the app), still give a title/kind and say so briefly — do NOT " +
    "invent facts. Output valid JSON only.";

  let content = "";
  if (item.sourceUrl) content += `URL: ${item.sourceUrl}\n`;
  if (item.rawContent) {
    // Cap pasted content so a huge note can't blow up the input.
    content += `Content: ${String(item.rawContent).trim().slice(0, 8000)}\n`;
  }
  if (!content) content = `Title: ${item.title || ""}`;

  const messages = [{role: "user", content}];
  // COST CONTROL: only attach the (expensive) web_fetch tool when there's
  // actually a URL to read; a plain note needs no tools. Cap fetched page
  // content (max_content_tokens) and uses so a big page can't balloon the
  // bill, and drop web_search entirely — enrichment reads the given link, it
  // doesn't need to browse the web.
  const hasUrl = !!(item.sourceUrl && String(item.sourceUrl).length > 0);
  const tools = hasUrl ? [
    {
      type: "web_fetch_20250910",
      name: "web_fetch",
      max_uses: 1,
      max_content_tokens: 5000,
    },
  ] : undefined;
  // With no tools there are no pause_turn rounds, so one pass suffices.
  const maxRounds = hasUrl ? 3 : 1;

  for (let round = 0; round < maxRounds; round++) {
    const resp = await fetch(ANTHROPIC_URL, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-api-key": apiKey,
        "anthropic-version": "2023-06-01",
      },
      body: JSON.stringify({
        // Haiku handles summarize/tag/connect well at ~1/5 the Opus price.
        model: "claude-haiku-4-5",
        max_tokens: 1000,
        system,
        messages,
        ...(tools ? {tools} : {}),
      }),
    });
    if (!resp.ok) return null;
    const data = await resp.json();
    messages.push({role: "assistant", content: data.content || []});
    if (data.stop_reason === "pause_turn") continue;
    const text = (data.content || [])
        .filter((b) => b.type === "text").map((b) => b.text).join("");
    const s = text.indexOf("{");
    const e = text.lastIndexOf("}");
    if (s < 0 || e <= s) return null;
    try {
      return JSON.parse(text.slice(s, e + 1));
    } catch (err) {
      return null;
    }
  }
  return null;
}

/**
 * Sends a push notification about a freshly enriched item to the user's devices.
 * @param {object} db Firestore.
 * @param {string} uid User id.
 * @param {object} update The enrichment update.
 * @param {Array} plans Active plans.
 * @return {Promise<void>} Nothing.
 */
async function notifyUser(db, uid, update, plans) {
  const userSnap = await db.collection("users").doc(uid).get();
  const tokens = (userSnap.data() || {}).fcmTokens || [];
  if (!Array.isArray(tokens) || tokens.length === 0) return;

  const linked = update.projectIds && update.projectIds.length ?
    (plans.find((p) => p.id === update.projectIds[0]) || {}).title : null;
  const nActions = (update.suggestedActions || []).length;
  const parts = [];
  if (linked) parts.push(`filed under ${linked}`);
  if (nActions > 0) parts.push(`${nActions} suggested action${nActions > 1 ? "s" : ""}`);
  const body = parts.length ? parts.join(" · ") :
    (update.summary ? String(update.summary).slice(0, 80) : "Ready in your Library");

  await admin.messaging().sendEachForMulticast({
    tokens,
    notification: {title: `Sophie saved: ${update.title}`, body},
    data: {type: "lifeitem"},
  });
}
