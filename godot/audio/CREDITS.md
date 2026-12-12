# Sound credits

Every recorded sound in `sfx/` added in play-test 1 is **CC0 (public domain)**: free for commercial use, no
attribution required. Credit is given anyway. Each licence was checked on the sound's own page on 2026-12-12.

`tools/godot/cut_sfx_playtest.py` cut the recordings into single sounds:
- it finds each footstep, trims it with a short fade, removes rumble below 70 Hz and levels the loudness;
- the grass also gets a small 2–6 kHz "crunch" boost.

`godot/tools/audio_decode.gd` decoded the source files (ogg/mp3) inside Godot first.

| Game files | Source | Author | Licence |
|---|---|---|---|
| `step_grass_1..6.wav` | [Footsteps grass.wav](https://freesound.org/people/emilgasi/sounds/685286/) and [Footsteps Grass.wav](https://freesound.org/people/HenKonen/sounds/682128/) (Freesound) | emilgasi, HenKonen | CC0 1.0 |
| `step_sand_1..6.wav` | [Fantozzi's Footsteps (Grass/Sand & Stone)](https://opengameart.org/content/fantozzis-footsteps-grasssand-stone) (OpenGameArt) and [Footsteps on sand.wav](https://freesound.org/people/Daphne_in_Wonderland/sounds/383490/) (Freesound) | Fantozzi, Daphne_in_Wonderland | CC0 1.0 |
| `step_wetsand_1..5.wav` | [footsteps in wet coarse sand.wav](https://freesound.org/people/bruno.auzet/sounds/539175/) (Freesound) | bruno.auzet | CC0 1.0 |
| `step_puddle_1..6.wav` | [puddle footsteps.wav](https://freesound.org/people/patchytherat/sounds/531566/) and [Walking in Puddles](https://freesound.org/people/pascalcolors/sounds/787465/) (Freesound) | patchytherat, pascalcolors | CC0 1.0 |
| `step_wet_1..6.wav` | [footsteps on wet concrete, sneakers (wind).wav](https://freesound.org/people/bushi3593/sounds/215990/) and [footsteps shoes wet gritty concrete…](https://freesound.org/people/kyles/sounds/454023/) (Freesound) | bushi3593, kyles | CC0 1.0 |
| `swim_stroke_1..4.wav` | [G54-26-Person Swimming.wav](https://freesound.org/people/craigsmith/sounds/438845/) (Freesound) | craigsmith | CC0 1.0 |
| `drip_1..5.wav` | [Water Drips](https://freesound.org/people/Zwecker/sounds/155457/) and [Dripping Water](https://freesound.org/people/eqavox/sounds/683343/) (Freesound) | Zwecker, eqavox | CC0 1.0 |
| `splash_big_1..2.wav` | [Water splash and sand footsteps](https://opengameart.org/content/water-splash-and-sand-footsteps) (OpenGameArt) | Peludo | CC0 1.0 (the author asks for credit) |
| `falls_roar_loop.wav` | [Waterfall 02 (loop).MP3](https://freesound.org/people/VKProduktion/sounds/215711/) (Freesound) | VKProduktion | CC0 1.0 |

The Freesound files were made from the public high-quality previews; the original WAVs need a Freesound login.

The remaining sounds in `sfx/` are made by `tools/godot/makesfx.py` (G6/G9/G11):
- concrete, tar, floor, wood and shallow-water steps;
- the old splashes and the rain loops;
- thunder, crickets, frogs, the underwater loop, the UI sounds.

The ambience beds in `beds/` come from the web game (`public/assets/audio`).
