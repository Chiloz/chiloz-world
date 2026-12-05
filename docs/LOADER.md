# Loading screen (December 2026)

The loading screen is the artwork loader: scene with Bunny and Penguin, animated CHILOZ WORLD logo and airship, seagulls, golden dust, a big progress bar with the game's real step names, and rotating tips.

Files: `public/loader/loading.css`, `loading.js`, `logo.webp`, `airship.webp`, `bg-1280.webp`, `bg-1920.webp`. Markup is the `#loading` block in `index.html`. Everything is scoped to `#loading` with an `ld-` prefix.

How it connects (no changes to main.js): `main.js` writes progress to `#loadBar` (`transform: scaleX`) and the step name to `#loadLabel`; `hud.ready()` adds `done` to `#loading`. `loader/loading.js` watches those, eases a big bar towards the real value (never reaches 100% before `done`), then fades out and frees its images. `#loading`, `#loadBar` and `#loadLabel` stay in the DOM because `pwa.js` (`?go=` shortcuts) and `main.js` look them up. `hud.fail()` now routes to `ChilozLoader.fail()`.

Fallback: `styles.css` still fades `#loading.done` if `loader/loading.js` is missing (`:not(.ld-live)`).

Phones: landscape only, as before (`orient.js`). In portrait the game's rotate screen shows, restyled in `loader/loading.css` to match (logo and scene). Tablets and desktop windows get the loader in any shape. Touch devices skip the expensive blend modes and filters. `prefers-reduced-motion` turns the animation off.

Options (JS): `ChilozLoader.options({autoEnter:false})` adds an "Enter World" button instead of the automatic fade.

Tests: `hudtest` 54/54, `pwatest` 38/38. Not tested on a real phone. Deploy: `firebase deploy --only hosting`.
