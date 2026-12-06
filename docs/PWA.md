# Chiloz World as an app (PWA)

Added 2026-12-03. The game installs to a phone, tablet or desktop like a real app, starts instantly, and runs offline.

## Files
| File | Job |
|---|---|
| `public/manifest.webmanifest` | name, icons (any + maskable), colours, `standalone`/`fullscreen`, 4 home-screen shortcuts (City, Beach, Town, Mountain) |
| `public/sw.js` | the service worker (caching, offline, update hand-over) |
| `public/pwa.js` | the page side: registers the worker, install button + iOS guide, offline download, update, wake lock, shortcuts |
| `public/icons/` | made by `python3 tools/makeicons.py` from the CHILOZ WORLD game logo (`tools/brand/chiloz-world-logo.png`; JOKACHI/JKC is a separate brand, not the app icon): 192/512, maskable, apple-touch, favicons, shortcut icons, 13 iOS launch images, `og-image.png` (1200x630 link-share preview). `public/favicon.ico` (16/32/48) is for search engines and old browsers. index.html carries absolute `og:image` / `twitter:image` URLs on https://chiloz-world.web.app |
| `tools/stamp.cjs` | predeploy: writes `version.json` (as before) and `precache.js` (file list + hashes, **not committed**) |
| `tools/pwatest.mjs` | 38 checks in headless Chromium (`node tools/pwatest.mjs`) |

## How it behaves
- **Shell** (html, js, css, vendor, icons, manifest; about 131 files) is installed with the app and served cache-first, so every module comes from one version.
- **World files** (`assets/**`: models, audio, textures, 28 MB) are cached as you play, or all at once with **Settings > App & offline > Save world for offline** (progress bar, "Clear saved world" frees it). Entries are keyed by content hash, so a changed file replaces itself.
- **Fonts and Firebase SDK** (gstatic) are cached stale-while-revalidate; offline, sign-in offers "Just me, offline".
- The three.js CDN script is answered from `vendor/three.min.js` (same r128 file).
- **Updates**: a new deploy installs beside the old version and waits. update.js shows "New update ready"; Reload calls `__pwa.applyUpdate()` (skipWaiting, then reload). Cold starts with nothing open take the new version at once. The shell version is a hash of the content, so a deploy that changes nothing offers nothing.
- Never cached: `version.json`, `sw.js`, `precache.js`, Firebase database/auth traffic, the NPC worker.
- Extras: offline / back-online pill, screen stays awake (setting), full-screen button, storage persistence request, title-bar colour follows the time of day, `?go=city|beach|town|mountain|hotel|mall|home|park|coffee|hollow|cabins` teleports after loading.

## Deploy
`git pull && firebase deploy --only hosting` (predeploy stamps). Nothing to configure. Service workers need https: it works on the deployed site and on localhost, not on a plain-http LAN address.

## Debug
- `?nosw=1` removes the worker and its `cw-*` caches (escape hatch if a phone ever gets stuck).
- `window.__pwa.status()`, `.registration()`, `.download()`, `.clear()`, `.applyUpdate()`.
- Local `python3 -m http.server` works without a build: the worker then caches only what is used ("dev" version).
- When adding a file under `public/` nothing needs registering: stamp walks the folder.

## Not done / ideas
Real-phone install test (iOS and Android); background sync for the wallet / quest progress; web push ("your friend is online"); Window Controls Overlay on desktop; app screenshots in the manifest (needs a few real in-game captures).
