/// Purpose: Compile-time feature flags for staged backend rollout.
/// Dependencies: none.
library;

/// When true, LifeItem enrichment runs SERVER-SIDE via the `enrichItem` Cloud
/// Function (Firestore trigger) — which also works while the app is closed and
/// sends push notifications. Flip this to `true` AFTER you deploy the functions,
/// so the client stops enriching (no double work / double cost) and relies on
/// the server. Leave `false` until then so the app enriches on-device.
const bool kServerSideEnrichment = false;
