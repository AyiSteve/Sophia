/**
 * Sophie backend — Claude proxy.
 *
 * Holds Sophie's own Anthropic API key (as a Cloud Functions secret) and proxies
 * the Claude Messages API on behalf of signed-in users, so end users never need
 * to supply their own key. Only authenticated Sophie users may call it.
 */
const {onRequest} = require("firebase-functions/v2/https");
const {defineSecret} = require("firebase-functions/params");
const logger = require("firebase-functions/logger");
const admin = require("firebase-admin");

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
      let uid;
      try {
        const decoded = await admin.auth().verifyIdToken(match[1]);
        uid = decoded.uid;
      } catch (e) {
        res.status(401).json({error: {message: "Invalid auth token"}});
        return;
      }

      // 2. (Optional) entitlement gate. Layer your subscription check here —
      //    e.g. a custom claim (decoded.subscriptionActive) or a Firestore
      //    users/{uid} doc. For now any signed-in Sophie user is allowed.
      //    TODO(subscription): enforce active subscription before proceeding.
      logger.info("claudeProxy request", {uid});

      // 3. Forward to Anthropic using Sophie's server-held key.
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
        logger.error("Anthropic upstream error", e);
        res.status(502).json({error: {message: "Upstream error"}});
      }
    },
);
