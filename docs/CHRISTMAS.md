# Christmas in Kopala (cloud Claude, 2026-12-25, on top of main cfd9aa9, app 1.0.0)
Merge the branch `christmas` into main, import, run `--xmastest` (31), look at it on the real screen, then a small update: version 1.0.1, kind=patch. Josaphat gives the OK to publish.

- `scripts/world/xmas.gd`: falling snow, white ground and trees, snow on roofs and streets, the tree with presents before JOKACHI TOWER (2, -130), 77 strings of lights, wreaths,
  snowmen, Santa hats, two carols. It shows from 24 December to 6 January by the computer's calendar and then goes by itself. `--noxmas` turns it off, tests do not have it.
- Settings > Atmosphere: "Christmas snow" Off / Light / Full (Full = roofs and streets, a second pass over the world's materials: only on High) and "Christmas tree, lights and hats".
- `weather.gd`: while it snows, rain and storm become thicker snow; nothing gets wet and nobody runs for cover. `foliage.gdshader` has a `snow` value.
- `world/snow_map.res`: height of the first thing under the sky, 1 m cells. After building work: `--xmasbake --noupdate --offline`.
- Presents: everybody once K250 and a hat (save `xmas`); the pink one is only for the account of owner "bunny": K2512.
- Carols: "Jingle Bells" (1857) and "Silent Night" (1818), free of rights, made by `tools/story/make_carols.py`.
- INDOORS (second round, 12:00): `scripts/world/xmas_inside.gd` measures any room you are in, or look into, with rays and hangs garlands with lights, wreaths, paper snowflakes and
  a tree with presents in a free corner. No list of rooms. Toured by the test: houses, five tower floors, CHILOZ TOWER, the mall, hotel, cafe, the six villas and our Villa. Lifts, canopies, the cave and the old vault stay as they are.
  A room it judges wrong: `inside.why` says what it measured.
- FRONT DOORS: a wreath and an arch of lights on 54 doors (Mini Town, Kopala Heights).
- FOOTPRINTS: everybody's (penguin feet, bunny paws), four minutes, with a crunch (`audio/sfx/step_snow_*.wav`) and a little puff. Only where snow lies: grass on Light, streets and plazas too on Full.
- Release notes: "Snow over Kopala, a Christmas tree with a present for everybody in front of JOKACHI TOWER, lights in the streets and wreaths on the doors, every room decorated, footprints in the snow".

Not checked: ships and the Oceanarium indoors, the short moment a room takes to be measured, real screen and fps (High with Full snow draws the world's surfaces twice), Forward+ and Mac, how the carols sound.
Pictures: `--xmasdemo=plaza|night|gift|city|street|town|mall --hour=20 --shot=a.png --shotframes=10`.

## fps on the real screen (Lenovo, HD Graphics 400, 2026-12-25), `--bench --xmas --quality=high|medium`
Median ms per picture, snow Off (mean of before and after) / Light / Full, one run each:
| | High | Medium |
|---|---|---|
| city noon | 170 / 162 / 169 | 108 / 98 / 127 |
| city night | 242 / 242 / 255 | 107 / 127 / 101 |
| Mini Town | 204 / 203 / 219 | 140 / 153 / 169 |

Light costs nothing that can be told from the noise here, Full about 5 to 20 %.
