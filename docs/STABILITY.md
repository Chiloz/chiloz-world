# Stability on iPhones (the "it keeps refreshing" problem)

## What was really happening
Nothing in the game reloads the page by itself (checked: no `location.reload` outside the Reload button, the Repair button and the new
controlled restart below). What iOS does is **kill the page** when memory runs short (WebKit "jetsam"), or take the WebGL context away,
and then show it again. From the player's side that looks exactly like a refresh. An installed Home Screen app has a smaller budget than a
Safari tab, which is why it felt worse than Firefox. An iPhone 7 Plus has 3 GB RAM and Safari reports only 2 cores for A9/A10 chips.

Contributors found in the code: multisampled anti-aliasing always on (the biggest single GPU allocation), full-size canvas and shadow map kept
while the app is in the background, no handling of context loss, no memory of a previous kill (every kill started at full graphics again and
showed the welcome card), update checks on every resume.

## What the code does now
| Piece | File | Behaviour |
|---|---|---|
| Kill / eviction memory | `stability.js` | A heartbeat flag. Found "alive" at start = killed in the foreground. A touch device reloading after being hidden, with no deliberate reload = evicted. Either lowers a **graphics cap** one level under where it died; 4 minutes of stable play lifts it one step, so good phones recover. |
| Low-memory mode | `main.js`, `quality.js` | While a cap is active: no anti-aliasing, governor never above the cap. `wantAntialias()` is also off for touch devices with ≤ 4 cores or ≤ 3 GB. |
| Old iPhone start level | `quality.js` | iOS, touch, ≤ 2 cores (A9/A10) start at level 0 (no shadows, 0.7× resolution) and may climb to 2. Newer iPhones, Android and desktop are unchanged and keep the full ladder. |
| Trim while hidden | `main.js` | On touch / low-memory devices the canvas shrinks to 1×1 and the shadow map is disposed when hidden, rebuilt on return. Assets the player needs are never unloaded. |
| Context loss | `main.js` | `webglcontextlost`: pause, `stability.noteLoss()` (lowers the cap). `webglcontextrestored`: trees free their CPU copies after upload (tens of MB), so the context cannot be refilled in place; the app saves the spot and does a **controlled restart**, skipping the welcome card, and you stand where you were. |
| Resume | `stability.js`, `main.js` | Position, camera and hour saved every 5 s and on hide; restored after a restart (Settings → Interface → "Resume where I left off"). Online players are placed by the server. |
| Update checks | `pwa.js`, `update.js` | At most every 20 minutes (plus a 30-minute timer), no longer on every resume. Reload button marks the reload intentional so it never counts as a crash. |
| Battery / heat | `uiprefs.js`, `main.js` | Settings → Display → Frame rate: "30 fps" halves GPU work. |

Rotate screen (`orient.js`): while it is showing, rendering and audio are suspended, so a portrait phone costs almost nothing.

## Limits (be honest with the owner)
* No real iPhone was available. Everything was tested in headless Chromium on a software GPU (FPS meaningless there; draw calls, heap, errors are meaningful).
* iOS can still kill the page; this makes it rarer, lighter on the next start, and invisible when it happens. It cannot be made impossible.
* The heap in the harness is ~480 MB in the software renderer, over the 260 MB budget in `PLAN.md`; unchanged from before this work.

## Tests
`node tools/stabilitytest.mjs` (24), `node tools/hudtest.mjs` (54, includes context loss and kill recovery in the real page), `node tools/govtest.mjs`.
Real-phone check: Settings → System shows device, graphics, draws, memory and "Restarts" live. If it says restarts happened, the cap is working.
