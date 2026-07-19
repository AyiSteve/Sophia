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
const crypto = require("crypto");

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

      const apiKey = ANTHROPIC_API_KEY.value();

      // --- Layered enrichment: cheap first, AI ONLY if needed --------------
      // 1) small processing (canonicalize + hash), 2) shared-cache lookup,
      // 3) OpenGraph cheap-enrich, 4) AI on miss, 5) store to the shared cache.
      const hasUrl = !!(item.sourceUrl && String(item.sourceUrl).length > 0);
      let tierA = null; // content understanding — shareable + cacheable
      let cacheRef = null;
      let cacheHit = false;
      let source = "note-ai";

      try {
        if (hasUrl) {
          const canonical = canonicalizeUrl(item.sourceUrl);
          cacheRef = db.doc(`enrichments/${hashKey(canonical)}`);
          const cached = await cacheRef.get();
          if (cached.exists) {
            tierA = cached.data();
            cacheHit = true;
            source = "cache";
          } else {
            const og = await fetchOgMeta(canonical);
            if (og && og.title && og.desc && og.desc.length >= 60) {
              // Rich metadata → understand from the short OG text (tiny call).
              source = "og-ai";
              tierA = await analyzeContent(
                  {text: ogText(og, canonical)}, item, plans, apiKey);
              if (!tierA) {
                tierA = ogToTierA(og, item); // AI hiccup → raw OG, still $0
                source = "og-raw";
              }
            } else {
              // No usable metadata (e.g. a JS-only video page) → let Claude read.
              source = "ai-fetch";
              tierA = await analyzeContent({url: canonical}, item, plans, apiKey);
            }
          }
        } else {
          // A note: hash its text so identical notes reuse one result.
          cacheRef = db.doc(`enrichments/${hashKey(String(item.rawContent))}`);
          const cached = await cacheRef.get();
          if (cached.exists) {
            tierA = cached.data();
            cacheHit = true;
            source = "cache";
          } else {
            tierA = await analyzeContent(
                {text: String(item.rawContent).slice(0, 8000)},
                item, plans, apiKey);
          }
        }
      } catch (e) {
        logger.error("enrichItem: understand failed");
      }
      logger.info(`enrichItem: source=${source} cacheHit=${cacheHit}`);

      if (!tierA) {
        await ref.update({status: "needs_review", updatedAt: now()});
        return;
      }

      // Cache the shareable content understanding for the next capture.
      if (cacheRef && !cacheHit) {
        try {
          await cacheRef.set({
            kind: tierA.kind || null,
            title: (tierA.title && String(tierA.title).trim()) || null,
            summary: (tierA.summary && String(tierA.summary).trim()) || null,
            keyPoints: strs(tierA.keyPoints),
            tags: strs(tierA.tags),
            people: strs(tierA.people),
            locations: strs(tierA.locations),
            lifeAreas: strs(tierA.lifeAreas).filter((a) => LIFE_AREAS.includes(a)),
            suggestedActions: normActions(tierA.suggestedActions),
            createdAt: now(),
          });
        } catch (e) { /* cache is best-effort */ }
      }

      // Tier B (personal): connect to THIS user's plans. A fresh AI analysis
      // already returned matches; a cache hit needs a tiny match call — but
      // only if the user actually has plans (otherwise skip AI entirely).
      let projectMatches = Array.isArray(tierA.projectMatches) ?
        tierA.projectMatches : [];
      if (cacheHit && plans.length > 0) {
        try {
          const m = await matchPlans(tierA, plans, apiKey);
          if (m && Array.isArray(m.projectMatches)) {
            projectMatches = m.projectMatches;
          }
        } catch (e) { /* leave unmatched */ }
      }
      const projectIds = projectMatches
          .filter((m) => m && (m.confidence || 0) >= 0.6 && m.projectId)
          .map((m) => String(m.projectId));

      const update = {
        status: "enriched",
        kind: tierA.kind || item.kind,
        title: (tierA.title && String(tierA.title).trim()) || item.title,
        summary: (tierA.summary && String(tierA.summary).trim()) || null,
        keyPoints: strs(tierA.keyPoints),
        tags: strs(tierA.tags),
        people: strs(tierA.people),
        locations: strs(tierA.locations),
        lifeAreas: strs(tierA.lifeAreas).filter((a) => LIFE_AREAS.includes(a)),
        projectIds,
        suggestedActions: normActions(tierA.suggestedActions),
        updatedAt: now(),
      };
      await ref.update(update);

      // Push notification (best-effort; no-op if no token / APNs not set up).
      try {
        await notifyUser(db, uid, update, plans);
      } catch (e) { /* ignore push failures */ }
    },
);

/** Normalizes a value into a trimmed, non-empty string array. */
function strs(v) {
  return Array.isArray(v) ?
    v.map((e) => String(e).trim()).filter((s) => s.length) : [];
}

/** Normalizes the model's suggestedActions into stored action objects. */
function normActions(v) {
  return (Array.isArray(v) ? v : [])
      .filter((a) => a && a.type)
      .map((a) => ({
        type: String(a.type),
        label: String(a.label || ""),
        payload: (a.payload && typeof a.payload === "object") ? a.payload : {},
        status: "suggested",
      }));
}

// Query params that are pure tracking noise — dropped so the same link always
// hashes to one cache key regardless of where it was shared from.
const TRACKING_PARAMS = [
  /^utm_/i, /^fbclid$/i, /^gclid$/i, /^igshid$/i, /^igsh$/i, /^mc_/i,
  /^ref$/i, /^ref_/i, /^si$/i, /^feature$/i, /^spm$/i, /^_hsenc$/i, /^_hsmi$/i,
];

/**
 * Canonicalizes a URL: lowercase host, strip the fragment + tracking params,
 * drop a trailing slash — so equivalent links share one cache entry.
 * @param {string} raw The raw URL.
 * @return {string} Canonical URL (or the trimmed input if unparseable).
 */
function canonicalizeUrl(raw) {
  try {
    const u = new URL(String(raw).trim());
    u.hash = "";
    u.hostname = u.hostname.toLowerCase();
    const keep = [];
    for (const [k, v] of u.searchParams) {
      if (!TRACKING_PARAMS.some((re) => re.test(k))) keep.push([k, v]);
    }
    u.search = "";
    keep.sort((a, b) => a[0].localeCompare(b[0]));
    for (const [k, v] of keep) u.searchParams.append(k, v);
    const s = u.toString();
    // Drop a trailing slash on the path so "/x" and "/x/" share a cache key.
    return s.replace(/\/(\?|$)/, "$1").replace(/\/$/, "");
  } catch (e) {
    return String(raw).trim();
  }
}

/** SHA-1 hex of a string — the shared-cache document id. */
function hashKey(s) {
  return crypto.createHash("sha1").update(String(s)).digest("hex");
}

/** Decodes the handful of HTML entities that appear in meta tags. */
function decodeEntities(s) {
  return String(s)
      .replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">")
      .replace(/&quot;/g, "\"").replace(/&#0?39;/g, "'").replace(/&#x27;/gi, "'")
      .replace(/&nbsp;/g, " ")
      .replace(/&#(\d+);/g, (_, n) => String.fromCharCode(parseInt(n, 10)));
}

/**
 * Fetches a page and extracts its OpenGraph/meta info WITHOUT any AI. Returns
 * null on non-HTML, error, or timeout — the caller then falls back to AI.
 * @param {string} url Canonical URL.
 * @return {Promise<object|null>} {title, desc, siteName, image} or null.
 */
async function fetchOgMeta(url) {
  try {
    const resp = await fetch(url, {
      redirect: "follow",
      signal: AbortSignal.timeout(8000),
      headers: {"user-agent": "Mozilla/5.0 (compatible; SophieBot/1.0)"},
    });
    if (!resp.ok) return null;
    const ct = resp.headers.get("content-type") || "";
    if (!ct.includes("text/html")) return null;
    const html = (await resp.text()).slice(0, 200000);
    const meta = (prop) => {
      const re = new RegExp(
          `<meta[^>]+(?:property|name)=["']${prop}["'][^>]*>`, "i");
      const tag = html.match(re);
      if (!tag) return null;
      const c = tag[0].match(/content=["']([^"']*)["']/i);
      return c ? decodeEntities(c[1]).trim() : null;
    };
    const titleTag = html.match(/<title[^>]*>([^<]*)<\/title>/i);
    const title = meta("og:title") ||
      (titleTag ? decodeEntities(titleTag[1]).trim() : null);
    const desc = meta("og:description") || meta("description");
    return {
      title: title || null,
      desc: desc || null,
      siteName: meta("og:site_name"),
      image: meta("og:image"),
    };
  } catch (e) {
    return null;
  }
}

/** Builds a compact text blob from OpenGraph metadata for the model. */
function ogText(og, url) {
  return [
    `Title: ${og.title}`,
    og.siteName ? `Site: ${og.siteName}` : null,
    `Description: ${og.desc}`,
    `URL: ${url}`,
  ].filter(Boolean).join("\n");
}

/** Raw OpenGraph → Tier A shape, used when the (tiny) AI call fails. */
function ogToTierA(og, item) {
  return {
    kind: item.kind || "link",
    title: og.title,
    summary: og.desc,
    keyPoints: [], tags: [], people: [], locations: [], lifeAreas: [],
    suggestedActions: [], projectMatches: [],
  };
}

const ENRICH_KINDS = [
  "note", "link", "video", "product", "pdf", "image", "screenshot", "voice",
  "email", "event", "document", "recipe", "article", "place", "file",
].join("|");

/**
 * The main enrichment AI call (Haiku). Understands content from either provided
 * [input.text] (cheap, no tools) or [input.url] (web_fetch, capped) and returns
 * full parsed JSON incl. plan matches + suggested actions, or null.
 * @param {{text?: string, url?: string}} input Content source.
 * @param {object} item LifeItem (for a kind hint).
 * @param {Array} plans Active plans [{id,title}].
 * @param {string} apiKey Anthropic API key.
 * @return {Promise<object|null>} Parsed enrichment JSON.
 */
async function analyzeContent(input, item, plans, apiKey) {
  const projectList = plans
      .map((p) => `{"id":"${p.id}","title":${JSON.stringify(p.title)}}`)
      .join(",");
  const system =
    "You are Sophie's enrichment engine. The user sent an item to save. " +
    "Understand it and return ONLY a JSON object, no prose:\n" +
    `{"kind":"${ENRICH_KINDS}","title":"short title","summary":"2-3 sentences",` +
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

  const useUrl = !input.text && !!input.url;
  const content = useUrl ? `URL: ${input.url}` : String(input.text || "");
  const messages = [{role: "user", content}];
  // web_fetch ONLY when we must read a page ourselves (no cheap text); capped.
  const tools = useUrl ? [
    {type: "web_fetch_20250910", name: "web_fetch",
      max_uses: 1, max_content_tokens: 5000},
  ] : undefined;
  const maxRounds = useUrl ? 3 : 1;

  for (let round = 0; round < maxRounds; round++) {
    const resp = await fetch(ANTHROPIC_URL, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-api-key": apiKey,
        "anthropic-version": "2023-06-01",
      },
      body: JSON.stringify({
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
    return parseJsonObject(data.content);
  }
  return null;
}

/**
 * Tier B: a tiny AI call that matches an already-understood item to the user's
 * plans (used on a cache hit, when re-analysis would be wasteful).
 * @param {object} tierA Cached content understanding.
 * @param {Array} plans Active plans [{id,title}].
 * @param {string} apiKey Anthropic API key.
 * @return {Promise<object|null>} {projectMatches:[...]} or null.
 */
async function matchPlans(tierA, plans, apiKey) {
  const projectList = plans
      .map((p) => `{"id":"${p.id}","title":${JSON.stringify(p.title)}}`)
      .join(",");
  const system =
    "Given a saved item and the user's active projects, return ONLY JSON " +
    "{\"projectMatches\":[{\"projectId\":\"id\",\"confidence\":0..1}]}. " +
    `Projects: [${projectList}]. Only match a project if truly related; ` +
    "return an empty array if none fit. Output valid JSON only.";
  const content = [
    `Title: ${tierA.title || ""}`,
    `Summary: ${tierA.summary || ""}`,
    `Tags: ${strs(tierA.tags).join(", ")}`,
  ].join("\n");
  const resp = await fetch(ANTHROPIC_URL, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "x-api-key": apiKey,
      "anthropic-version": "2023-06-01",
    },
    body: JSON.stringify({
      model: "claude-haiku-4-5",
      max_tokens: 300,
      system,
      messages: [{role: "user", content}],
    }),
  });
  if (!resp.ok) return null;
  const data = await resp.json();
  return parseJsonObject(data.content);
}

/** Extracts the first JSON object from Claude text content blocks (or null). */
function parseJsonObject(contentBlocks) {
  const text = (contentBlocks || [])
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
