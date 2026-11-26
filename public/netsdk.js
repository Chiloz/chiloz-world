/* ==========================================================================
   netsdk.js — hands net.js ONE object with the Firebase functions it needs, from either
     'firebase'  the real SDK, loaded from Google's CDN as ES modules (needs apiKey in firebase-config.js and a network), or
     'local'     localdb.js (same functions, same shapes, same-device tabs only; no apiKey needed).
   Choice: `?local=1` forces local, an apiKey chooses firebase, otherwise local. If the CDN cannot be reached the result is { mode: 'failed', error }
   (the game then offers solo play instead of pretending to be online).
   ========================================================================== */
import { FIREBASE_CONFIG, SDK_VERSION, OWNERS } from './firebase-config.js';
import { createLocalSdk } from './localdb.js';

export async function loadSdk({ params = new URLSearchParams(location.search), cfg = FIREBASE_CONFIG } = {}) {
  const forceLocal = params.get('local') === '1';
  if (forceLocal || !cfg.apiKey) {
    const o = params.get('owner');                                      // local mode only: try the Villa with an owner's email
    return createLocalSdk({ ownerEmail: OWNERS[o] || null });
  }
  const base = 'https://www.gstatic.com/firebasejs/' + SDK_VERSION + '/';
  try {
    const timeout = new Promise((_, rej) => setTimeout(() => rej(new Error('timed out reaching Google (gstatic.com)')), 12000));
    const [A, Au, D] = await Promise.race([Promise.all([import(base + 'firebase-app.js'), import(base + 'firebase-auth.js'), import(base + 'firebase-database.js')]), timeout]);
    return Object.assign({ mode: 'firebase' }, A, Au, D);
  } catch (error) {
    return { mode: 'failed', error: String(error && error.message || error) };
  }
}
