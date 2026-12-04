# Interface: HUD, Settings, landscape (December 2026)

## HUD
Top-left **dock** (`#dock`, flex): clock card (`#clockCard`: time, phase, money) · journal icon · bag icon · camera icon. Tap the clock card for
sun / date / weather / moon / total earned (`#clockMore`, also a standing option in Settings → Interface).
* The money on the clock card is the **wallet balance** (what you can spend). Lifetime earned is in the details. If the owner wants lifetime earned on the card, change `paintMoney` in `main.js` (one line).
* Bag and journal are SVG icon buttons with `aria-label`/`title` (the bag's carries the balance). Their old injected CSS had absolute positions that hid them; `quests.js`/`shops.js` now only set colours.
* The joystick (`#stick`, size via `--stick`) has nothing around it; the old "Stick" button lives in Settings (`#qStick`).

## Settings (`settings.js`, markup in `index.html#panel`)
Home = quick buttons (Time, Sound, Stick, Clean view) + account + 7 cards: Display & Graphics, Audio, Controls, Gameplay, Interface, Accessibility, System.
All pre-existing ids kept (checked: none missing, none duplicated). New controls: resolution, shadows, frame cap, joystick size, minimap, interface size,
motion, details card, hints, names, contrast, resume. System: live performance, Repair (clears app caches, keeps progress), Reset (graphics/controls/interface/accessibility only).
Prefs: `uiprefs.js` (`cw.ui.v1`), applied as classes and CSS variables on `<html>`.

## Landscape only (`orient.js`)
Phones only (coarse pointer and physical short side < 600 px, so iPads and desktop windows are never blocked). Portrait shows `#rotate`, suspends the game, resumes on rotation.
`screen.orientation.lock` is attempted where it exists (Android, installed or full screen); the manifest says `landscape`. **iOS Safari and Home Screen apps cannot be locked**: the rotate screen is the mechanism there, with a tip about Portrait Orientation Lock. `?orient=any` bypasses it for debugging.

## Tests
`node tools/hudtest.mjs` (overlap at 667×375, 736×414, 844×390, 932×430; money; icons; every settings category; portrait/landscape; desktop and iPad untouched; context loss).
