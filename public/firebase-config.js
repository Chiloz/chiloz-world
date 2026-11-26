/* ==========================================================================
   firebase-config.js — the ONLY file you edit to switch the online game on. (HANDOFF.md, "Turn the online game on", has the 6 clicks.)

   apiKey / appId : Firebase console -> Project settings (gear) -> General -> "Your apps" -> the Web app (</>) -> SDK setup and configuration.
                    A web apiKey is NOT a secret (it only names the project; the database rules are what protect the data), so it is fine to commit it.
                    Leave apiKey empty and the game runs in same-device test mode (localdb.js) with no account system.
   databaseURL    : Realtime Database -> Data tab, the address at the top. Databases made in us-central1 look like the line below;
                    other regions look like https://chiloz-world-default-rtdb.europe-west1.firebasedatabase.app (copy it exactly).
   ========================================================================== */
export const FIREBASE_CONFIG = {
  apiKey: 'AIzaSyBgTJbDpMmxcQS3iMVW7GP-mwXJIyen8TU',
  authDomain: 'chiloz-world.firebaseapp.com',
  databaseURL: 'https://chiloz-world-default-rtdb.firebaseio.com',
  projectId: 'chiloz-world',
  appId: '1:521611557001:web:1e20f80d72aece75fc2e58'
};

/* the Firebase web SDK is loaded from Google's CDN as ES modules (D-06: no bundler). Pinned to an exact version. */
export const SDK_VERSION = '10.14.1';

/* the two owner accounts. They MUST match database.rules.json (which is what really enforces it; this copy only decides what the screen offers). */
export const OWNERS = { penguin: 'josaphatkychiloz@gmail.com', bunny: 'spikesam019@gmail.com' };

/* The Villa plot in database units (decimetres), same numbers as the "presence" rule in database.rules.json: x -24..30 m, z 193..227 m */
export const VILLA_PLOT_DM = { x0: -240, x1: 300, z0: 1930, z1: 2270 };

/* Phase 5: the address of the Cloudflare Worker that talks to Gemini for the residents (HANDOFF.md, "Turn the residents' voices on").
   Looks like https://chiloz-world-npc.YOUR-SUBDOMAIN.workers.dev  (no slash at the end). Empty = the residents answer with their built-in lines only. */
export const NPC_WORKER_URL = 'https://chiloz-world-npc.josaphat-chilokoto.workers.dev';
