# Graphics + atmosphere update (G11): report

Done in one unattended session on 2026-12-12, on penguin-Linux. Everything is pushed to `main`.
**Nothing was released, the updater feed was not touched and nothing was deployed.**

## What changed

### Sky (`scripts/atmos/sky.gd`, `shaders/sky.gdshader`, `shaders/atmos.gdshaderinc`)
- **Sun:**
  - It follows Kopala's real path (latitude 13° S): it rises in the east and sets in the west.
  - It drives the main light and the shadows.
  - Its colour and strength change with height and with the clouds.
  - Sunrise and sunset are orange and pink.
- **Moon:**
  - It goes through its phases over a 29.5-day cycle.
  - At night it gives soft blue moonlight, from very faint at new moon to bright at full moon.
  - It casts shadows when the sun is down.
- **Night sky:** stars (two twinkling layers that turn slowly) and a Milky Way band.
- **Clouds** drift with the wind. They cover more of the sky and turn darker as the weather gets worse.
- **Lighting:**
  - AgX tonemapping, glow, a little extra colour and contrast.
  - Haze at dawn and dusk, morning mist, and thicker fog in storms.
  - SSAO and volumetric fog only work on Forward+ (see "Renderer").
- **Shared clock:** all of this reads the same clock as everyone online, through `Net.world_game_hours()`. So the sun, moon, phase and weather are the same for every player. Offline, the game uses its own day counter.
- **Water reflections** use this same sky.

### Weather (`scripts/atmos/weather.gd`, `rain.gd`)
- **Kinds of weather:** clear, cloudy, rain and storm.
  - Each 3-game-hour spell is picked from the shared clock, so everyone online gets the same weather.
  - Odds: about 42 % clear, 28 % cloudy, 18 % rain and 12 % storm.
  - A storm never comes straight after clear weather.
  - The change from one spell to the next takes 45 minutes.
- **Rain:**
  - 7000 GPU raindrops around the camera, slanted by the wind.
  - 260 splashes on the ground, plus rings on water.
- **Wet ground:** the ground gets darker and shinier while it rains, then dries slowly.
- **Storms:**
  - The sky goes grey and the fog thickens.
  - Lightning comes with a visible bolt, a flash, and thunder delayed by the distance (sound travels at 343 m/s).
- **Rain sound:** a light and a heavy rain loop.
- **Storm wind:** a quiet gust bed plays only outdoors and only in storms, at no more than 12 % volume. Wind audio stays subtle, as you asked.

### Wind
- One global wind: a direction that turns slowly, a strength, and gusts. Storms make it much stronger.
- It moves:
  - all 560 trees (they bend and their leaves flutter, `shaders/foliage.gdshader`)
  - the new lifeguard flags on Samfya Beach
  - the slant of the rain
  - the clouds
  - the waves and ripples on the water

### Water (`shaders/water.gdshader`, `water_simple.gdshader`, `scripts/life/water.gd`)
- **Surface:**
  - Waves that grow with the wind and in storms. The sea stays calmer near the beach.
  - Ripples and rain rings.
- **Looking into it:**
  - Refraction: you see the bottom through the water, bent.
  - Depth colour: each of sea, lake, stream and pool absorbs light differently.
- **Edges and reflections:**
  - Foam along the shore, and whitecaps in storms.
  - Reflections of the real sky, plus sun and moon glints.
- **From under water:** Snell's window, a bright circle of sky with darker water around it.
- **Swimming** follows the moving surface (`wave_at`). Swimming, diving and the underwater view all still work; the tests check this.

### Deep water (`scripts/atmos/deepwater.gd`, `shaders/seabed.gdshader`, `tools/world_import.gd`)

| Body | Before | Now |
|---|---|---|
| Sea | flat, 1.6 m | Sand slope (about 1.7 m deep 20 m out), then reef (6–9 m deep, 700 rocks), then a drop-off to about 42 m at 118 m out, then 50–55 m. |
| Park lake | 1.6 m | A bowl about 7.7 m deep in the middle |
| Hotel pool | 0.2–1.1 m | The old entry steps, then 1.2 → 3.2 m |
| Villa pool | 1.1–1.5 m | 1.3 → 2.7 m |

- **Not changed:** the mountain lake was already about 11 m deep. The fountains and pond stay shallow on purpose.
- **Detail from the surface:** the deep seabed is only drawn while you are under the sea, and the reef band fades out after 260 m. So the deep seabed is never drawn in full detail from above.
- **Caustics** play on the shallow floors.
- **Under water** (`shaders/underwater.gdshader`):
  - The view gets darker, bluer and foggier the deeper you go.
  - Light rays show near the surface, with a slight wobble.
- **Safety:**
  - If you end up under the ground (ground above you and nothing below, for 1.2 s), you are put back on the nearest shore.
  - 210 m past the beach, a current pushes you back, with a message.

### Footsteps (`scripts/character.gd`, `scripts/sound/sound.gd`)
- **Synced to the walk:** every character's walk animation now sends a signal when a foot lands, and the step sound plays then.
- **Who:**
  - you
  - the residents and hotel staff
  - other online players
- **How others sound:** their steps are 3D and only heard within 20 m.
- **Surfaces:** grass, **sand** (Samfya Beach), tar, **concrete** (pavements and plazas outdoors), indoor floor, wood, shallow water, and **puddles** on wet hard ground while it rains.

### Settings (`scripts/settings.gd`, `scripts/hud.gd`)
A new **Atmosphere** card. Every effect has a switch with a default for each preset:

- **Clouds:** Off, Simple or Detailed.
- **Water:** Simple, Good or Best.
- **Rain drops:** Off, Light or Full.
- **On/off switches:**
  - weather changes
  - lightning
  - splashes
  - wet ground
  - tree sway
  - stars
  - sky reflections
  - glow
  - haze
  - moonlight shadows
  - underwater rays and caustics
  - SSAO
  - volumetric fog
- **Low preset:** turns off the expensive effects (glow, reflections, wet ground, sway, splashes, underwater effects) and uses simple water and clouds.

**Renderer:** you can choose **Compatibility** (the default) or **Forward+**.
- Forward+ adds SSAO and volumetric fog.
- The choice is saved in `user://renderer.cfg` and applies after a restart.
- If a Forward+ start does not reach 20 s of play, the next start goes back to Compatibility by itself.
- Checked here: the file really switches between the Vulkan and OpenGL renderers.

### Tools and test
- `--g7atmos` is a new headless test with **57 checks**. It covers:
  - the sun and moon positions, phases and moonlight
  - the weather hash, its spread, and that it uses the shared clock
  - clouds, rain, splashes, wind and lightning
  - wet ground and its Settings switch
  - water quality switching
  - the depths of the lake, pools, reef and drop-off
  - a deep dive, the underwater view, the boundary and the stuck rescue
  - tree sway and the flags
  - footsteps: beach sand, steps synced to the walk, puddles, resident steps
  - sounds
  - the settings for every effect and the presets
- `--bench` measures FPS at 4 spots.
- `--tour=dir` takes the screenshots.
- `--waterprobe` prints water depths.
- `--moonphase=` forces a moon phase.
- `tools/parse_check.tscn` checks every script with the autoloads present.
- Test and bench runs no longer write your settings file. Before this fix, a `--quality=low` run overwrote the saved settings.

## Addons and assets used

| What | Licence | Choice and why |
|---|---|---|
| **Godot Editor MCP** (hybridindie/godot-mcp, `godot/addons/godot_mcp/`, 2026.11.04) | MIT | Installed and enabled, as you asked. Editor only; left out of the three exports by the export filter. |
| **Sky3D** (TokisanGames) | MIT | **Not used.** It does support Compatibility. But it takes over the WorldEnvironment and the lights and runs its own clock. The game's shared online clock, street lamps, night sounds and tests all depend on `main.sun/moon/env/night`. A small custom sky (about 400 lines) fits better. |
| **Boujie Water Shader** | MIT | **Not used as an addon.** It is a single ocean plane that follows the camera, and it does not fit the baked pools, lakes and streams. Its Gerstner-wave method is borrowed in `water.gdshader`. |
| **Waterways** | MIT | **Not used.** Godot 3, rivers only, no reflections. |
| Rain, thunder and step sounds (sand, concrete, puddle) | ours | Generated by `tools/godot/makesfx_atmos.py` (numpy, filtered noise). Your recordings cover city, forest, nature and river beds, but not rain, thunder or footsteps. The older steps (grass, tar, floor, wood, water) were also generated, in G6. No CC0 downloads were needed. |
| Storm gust bed | yours | `citywind.mp3` from your recordings, kept very quiet. |

## FPS before and after
Measured on penguin-Linux: Intel HD 400, Compatibility renderer, preset High, 3 s settle then 6 s measure.
Files: `godot/docs/atmos/fps_before.txt`, `fps_after.txt` and `fps_after_low.txt`.

| Spot | Before (High) | After (High) | After (Low) |
|---|---|---|---|
| City, noon | 7.9 | 9.5 | 23.6 |
| Samfya Beach, noon | 13.8 | **9.5** | 29.5 |
| Mountain lake, noon | 11.8 | 10.4 | 28.1 |
| City, night | 10.4 | 8.8 | 21.5 |

- **The beach costs the most.** The big sea now does refraction, depth and foam over a large part of the screen.
- **Water "Good"** (no foam or whitecaps) and **"Simple"** (no screen reads) bring the cost back down.
- **This GPU is far below the "mid/high PC" target.** On a GTX 1060 or RX 580 class card these effects should be cheap. Please run `godot --path godot -- --bench --quality=high` on such a machine.
- The "before" numbers were taken with the editor open, so they were slightly lower.

## Screenshots
Before: `godot/docs/atmos/before/`
- sunrise
- midday
- sunset
- night_moon
- park_depth
- ocean_dropoff

After: `godot/docs/atmos/after/`
- sunrise
- midday
- sunset (cloudy)
- night_moon (full moon)
- storm
- beach_rain
- park_depth
- ocean_dropoff
- pool_depth

All after shots are also on one page: `godot/docs/atmos/after/contact_sheet.jpg`.

## Moved to `suggested_to_delete/`
- `sets"q`: 99 KB of `git diff --stat` output that a pager saved by accident in the repo root. The reason is listed in `suggested_to_delete/README.md`.

## Unsolved and known limits
- **Plants and grass don't move with the wind.** In the baked world they are merged into the same meshes as the buildings and ground, so they can't be separated. Only the trees and flags move. Fixing this needs a re-bake that keeps plants as separate meshes.
- **Forward+ was never seen running here.** On this HD 400 it never got past loading in 10 minutes. The SSAO and volumetric-fog code paths are written but untested on screen. The automatic fallback protects players whose drivers can't handle it.
- **Lightning is not synced.** Each player sees their own lightning; storms themselves are synced.
- **Reef rocks have no collision.** You swim through them; this keeps the cost down.
- **Pier pilings** may now stand above the deeper seabed further out. I did not see a gap in the shots, but I did not check all of them.
- **Wet surfaces** may also darken a few interiors that are baked into outdoor chunks. Hotel and mall interiors are excluded.
- **The generated sounds** (rain, thunder, new steps) are plausible but are not real recordings.
- **Audio** could not be listened to here (the sandbox has no sound device). Please check the volumes on your speakers: the rain, the storm gusts, and other players' steps.

## Needs your decision before release
1. **Renderer default.** Keep Compatibility as the default (safe everywhere, which is my suggestion), or switch to Forward+ on machines that can handle it.
2. **The `*.png.import` / `*.jpg.import` changes in `godot/world/`.** Your editor switched these world textures to VRAM compression. I did not commit them because they are your local changes. Committing them makes the textures smaller in memory, but the import takes longer.
3. **Generated sounds vs real recordings** for rain, thunder and footsteps.
4. **Re-import on next open.** The world chunks have new root names because of the deep-water cuts, so your editor will re-import the world once (a few minutes).
5. **Release type.** This needs a **full release**, not a patch: new shaders, a changed import, and new project settings (`[shader_globals]`, the renderer override). Say when, and which version number (0.11.0 suggested).
6. **Website.** Nothing changed on the web side, so no `firebase deploy` is needed for this.
