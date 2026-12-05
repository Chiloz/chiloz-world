/* ==========================================================================
   main.js — CHILOZ WORLD entry point (Three.js r128).
   Scene, renderer, camera, lights, texture loading and the animation loop.
   Everything else lives in its own module:
     config.js       constants + house placement      environment.js  terrain · wind · grass · sky · day/night
     house.js        the 3D house                      controls.js     look/walk + collisions
     hud.js          clock + transport bar
     trees.js        17 procedural tree species, scatter, wind sway
     leaves.js       leaves that fall from the trees and drift on the wind
     weather.js      calm / mild / windy director that drives `wind`
     quality.js      quality tiers + adaptive governor      detail.js   distance culling for small props + pooled point lights
     audio.js        the AudioManager (one AudioContext)    audiosynth.js  ambience loops, computed in a worker
     ambience.js     zones, wind, water, birds, footsteps on top of audio.js
     parkfield.js    the shape of the park, lake and stream (one analytic description shared by terrain, grass, water, trees)
     parkstruct.js   stone paths, pergola, benches, bridge, docks, gazebo, lamps, bonfire
     parknature.js   boulders, lily pads, reeds, flowering shrubs, ducks
     water.js        lake + stream + cascade shader, ripples        splash.js  droplets, foam rings, lens drops, spray, mist
     debug.js        performance probe + ?debug=1 overlay (import it FIRST: it counts audio nodes)
   Units: 1 world unit = 1 metre.  +X = east, +Y = up, -Z = north.
   ========================================================================== */
/* global THREE */
import { createDebug } from './debug.js';
import { HOUSE, EYE, smooth } from './config.js';
import { createClock, DAY_LENGTHS } from './clock.js';                  // Phase 3: calendar + day length
import * as AS from './astro.js';                                       // Phase 3: real sun / moon / planets / stars over Lusaka
import { createSkyFx, loadSkyData } from './skyfx.js';                  // Phase 3: 5,044 stars, planets, constellation guides
import { createSkyWeather } from './skyweather.js';                     // Phase 3: clouds, rain, thunderstorms
import { createRain } from './rain.js';
import { createEnvironment, terrainH, wind, PAD_Y, SKYU } from './environment.js';
import { createQuality, detectDevice, wantAntialias } from './quality.js';
import { createStability, saveSession, loadSession } from './stability.js';   // how the last visit ended (killed? memory?), and where you stood
import { createUiPrefs, frameGapMs } from './uiprefs.js';                       // interface / accessibility / performance options
import { createSettings } from './settings.js';                                  // the categorised Settings menu
import { createDetail } from './detail.js';
import { createAudio } from './audio.js';
import { createAmbience } from './ambience.js';
import { buildHouse } from './house.js';
import { createControls } from './controls.js';
import { createHud } from './hud.js';
import { createTrees } from './trees.js';
import { loadModels, glbStatus } from './models.js';                      // Phase 6: GLB packs (?glb=1)
import { createGroundCover } from './groundcover.js';
import { createJokachiTower } from './jokachitower.js';                           // JOKACHI TOWER: 26 streamed levels, lift, stairs, owners' floor
import { playerActor, guestActor } from './toweraccess.js';
import { createCity, CITY } from './city.js';                                  // Phase 8: city block
import { SPAWN as CITY_SPAWN } from './cityplan.js';
import { createWildlife } from './wildlife.js';                          // Phase 7: animals + statue
import { createLeaves } from './leaves.js';
import { createWeather } from './weather.js';
import { createParkStructures } from './parkstruct.js';
import { createParkNature } from './parknature.js';
import { createWater } from './water.js';
import { createSplashFX } from './splash.js';
import { LC, SPUR, waterY } from './parkfield.js';
import { createRoads } from './roads.js';
import { createTown } from './townbuild.js';
import { createStreetLights } from './streetlights.js';
import { createPeaks } from './peaks.js';
import { extraLamps } from './lampfill.js';
import { createParkPlay } from './parkplay.js';
import { roadNearest } from './layout.js';
import { createCoffeeShop } from './coffeeshop.js';
import { createMinimap } from './minimap.js';
import { createMall } from './mall.js';
import { MALL_NAME } from './malldata.js';
import { createCabins } from './cabins.js';
import { createUnderworld } from './underworld.js';
import { watchForUpdates } from './update.js';                                // the wilderness: mountain, caves, haunted hollow
import { createMountain } from './mountain.js';
import { createHollow } from './hollow.js';
import { createBeach } from './beach.js';
import { createHotel } from './hotel.js';
import { createActions } from './actions.js';
import { createInteractions } from './interact.js';                       // Gameplay Phase 1: the Universal Interaction Framework
import { wireWorldInteractions } from './interactworld.js';
import { createDialogue } from './dialogue.js';                          // Gameplay Phase 2: structured dialogue, relationships, social actions
import { createInventory } from './inventory.js';                       // Gameplay Phase 3: wallet + bag (pure logic)
import { createQuestWorld } from './questworld.js';                      // Gameplay Phase 4: quests, favours, Explorer's Atlas
import { createEconomy } from './shops.js';                              // Gameplay Phase 3: shops, bag panel, gifts, selling fish
import { allShopSites } from './shopsites.js';
import { createQuests } from './quests.js';                               // Phase 7: coins, kwacha and errands (Kopala Journal, key Q)
import { coffeeToWorld } from './layout.js';
import { createBillboards } from './billboards.js';
import { tooSteep, wildNoWalk, walkHeight, lakeFQ } from './wilds.js';
import { cabinTreeExtras, northWoodExtras } from './layout.js';
import { buildVilla } from './villa.js';
import { createAvatar } from './avatar.js';
import { createNpcs } from './npc.js';
import { loadSdk } from './netsdk.js';                                      // Phase 4: online play (real Firebase, or same-device test mode)
import { createNet } from './net.js';
import { createRemote } from './remote.js';
import { createHomes, VILLA_BOX } from './homes.js';
import { createAccounts } from './accounts.js';
import { createTalk } from './talk.js';                                    // Phase 5: talking to the residents (AI through the Worker, built-in lines as the fallback)
import { NPC_WORKER_URL } from './firebase-config.js';
import { DEFAULT_WORLD, cleanWorld, worldTime, weatherAt } from './sharedsky.js';

/* ornamental trees framing the coffee shop site (forced placements; see trees.js `extras`) */
const COFFEE_TREES = [['jacaranda', 227, -9], ['maple', 227, 11], ['poplar', 223, -25], ['birch', 224, 25], ['oak', 184, -27], ['jacaranda', 181, 28], ['maple', 205, -28], ['birch', 203, 29]];

const $ = id => document.getElementById(id);
const stage = $('stage'), canvas = $('gl');

/* ---------- renderer / scene / camera ---------- */
/* How did the last visit end? A phone that keeps getting its page killed settles on lighter graphics (and starts without multisampling) instead of
   reloading in a loop. This runs before anything heavy is allocated. */
const coarse0 = matchMedia('(pointer: coarse)').matches;
const nav0 = (performance.getEntriesByType && performance.getEntriesByType('navigation')[0]) || null;
const stability = createStability({ touch: coarse0, navType: nav0 ? nav0.type : 'navigate' });
const stab = stability.begin();
window.__stability = stability;
const prefs = createUiPrefs({ root: document.documentElement });
window.__uiprefs = prefs;
let renderer;
try {
  renderer = new THREE.WebGLRenderer({ canvas, antialias: wantAntialias({ lowMemory: stability.lowMemory }), powerPreference: 'high-performance' });
} catch (err) {
  $('loadLabel').textContent = 'This scene needs WebGL, which your browser has turned off.';
  throw err;
}
renderer.outputEncoding = THREE.sRGBEncoding;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.setClearColor(0x000000, 1);
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFShadowMap;

const scene = new THREE.Scene();
/* performance probe: always counting, overlay only with ?debug=1. Budgets per tier are the ones written in PLAN.md. */
const PERF_BUDGET = { Low: { calls: 350, tris: 450000 }, Medium: { calls: 500, tris: 900000 }, High: { calls: 650, tris: 1500000 } };
let debug = null;
const camera = new THREE.PerspectiveCamera(66, 1, 0.1, 3000);
camera.rotation.order = 'YXZ';

/* ---------- lights (colours/intensities are driven by environment.applyTime) ---------- */
const sun = new THREE.DirectionalLight(0xffffff, 1);
const moon = new THREE.DirectionalLight(0x8fb4ff, 0);
const hemi = new THREE.HemisphereLight(0xffffff, 0x1b2a14, 0.5);
scene.add(sun, moon, hemi, sun.target);
sun.target.position.set(HOUSE.x, PAD_Y, HOUSE.z);
sun.castShadow = true;
sun.shadow.mapSize.set(2048, 2048);
Object.assign(sun.shadow.camera, { left: -32, right: 32, top: 32, bottom: -32, near: 20, far: 420 });   // follows the player every frame; size + resolution come from the quality tier
sun.shadow.bias = -0.0004; sun.shadow.normalBias = 0.05;

const env = createEnvironment({ scene, renderer, lights: { sun, moon, hemi } });
const weather = createWeather({ wind, startMood: 'mild', startDeg: 0 });   // drives `wind` every frame
const clock = createClock({ startHour: 16.5 });                            // date + hour + day length (saved)
let ambience;                                                               // (declared here: the thunder callback needs it)
const skyWx = createSkyWeather({
  getClimate: () => AS.climate(clock.day), getHour: () => clock.hour,
  onThunder: (dist, power) => { if (ambience) ambience.thunder(dist, power); },
  onWindMood: m => weather.set(m)                                           // storms ask for a windy spell; 'auto' hands the wind back
});
let skyfx = null, rain = null;
const detail = createDetail({ scene });                                    // distance culling + the pooled point lights
const audio = createAudio();                                               // ONE AudioContext; starts on the first tap / click / key

/* ---------- state ---------- */
let simT = clock.hour;                              // civil hours since midnight in Lusaka
let tower, npcs, avatar, minimap, house, controls, hud, trees, leaves, park, nature, water, fx, world, roads, coffee, mall, cabins, villa, quality, town, lamps, parkPlay, caves, mountain, peaks, hollow, under, beach, boards, hotel, actions;
let elapsed = 0, lastWhere = null, npcUser = 99;
let net, remote, homes, acct, talk, quests, interact, dialogue, inventory, economy, questWorld;                                        // Phase 4 + 5
const shared = { on: false, world: DEFAULT_WORLD, wxT: 0, localDay: null, localMin: null };
const pub = { t: 0, x: 1e9, z: 1e9, yaw: 0, a: -1, keep: 0 };
const whereEl = $('where');

function resize() {
  const w = Math.max(1, stage.clientWidth), h = Math.max(1, stage.clientHeight);
  renderer.setSize(w, h, false);
  camera.aspect = w / h;
  camera.fov = camera.userData.baseFov = w / h < 0.8 ? 78 : 66;
  camera.updateProjectionMatrix();
  if (fx) { fx.setView(renderer.domElement.height, camera.fov); fx.resize(); }
}
window.addEventListener('resize', resize);

/* ---------- lifecycle: pause reasons, memory while hidden, lost graphics, saved spot ---------- */
const suspendedBy = new Set();                       // 'orient' (phone held upright), 'gl' (graphics context lost); the loop idles while this is not empty
let needResync = false;
function setSuspended(why, on) {
  const had = suspendedBy.size > 0; on ? suspendedBy.add(why) : suspendedBy.delete(why);
  const now = suspendedBy.size > 0; if (now === had) return;
  try { audio.setPaused(now); } catch (_) { /* audio not ready yet */ }
  if (now) window.dispatchEvent(new Event('blur'));  // lets go of held keys and the joystick
  else { needResync = true; resize(); }               // the stage may have changed shape while we were away; the clock does not jump
}
window.addEventListener('cw:orient', e => setSuspended('orient', !!(e.detail && e.detail.blocked)));
if (window.__orient && window.__orient.blocked()) setSuspended('orient', true);

/* While the page is hidden, give back the biggest allocations that are cheap to rebuild: the canvas back buffer (and its multisample buffers) and the shadow map.
   iOS ends the pages that look heaviest when it needs memory, so a hidden game that is small survives much more often. Textures and models are kept. */
const trimOnHide = () => coarse0 || stability.lowMemory;
function trimMemory() {
  if (!trimOnHide()) return;
  try { renderer.setSize(1, 1, false); if (sun.shadow.map) { sun.shadow.map.dispose(); sun.shadow.map = null; } } catch (_) { /* best effort */ }
}
function restoreAfterHidden() { try { if (trimOnHide()) resize(); needResync = true; } catch (_) { /* best effort */ } }

/* the phone can take the graphics context away (memory / GPU pressure) and give it back: keep still, and rebuild what was drawn into a texture */
let glLost = 0;
const glReloaded = (() => { try { const t = Number(sessionStorage.getItem('cw.glreload')); sessionStorage.removeItem('cw.glreload'); return Number.isFinite(t) && Date.now() - t < 60e3; } catch (_) { return false; } })();
canvas.addEventListener('webglcontextlost', e => {
  e.preventDefault(); glLost++; setSuspended('gl', true);
  try { stability.noteLoss(quality ? quality.level : undefined); } catch (_) { /* optional */ }
});
/* Three.js keeps no CPU copy of the tree meshes (trees.js frees them after upload: tens of MB on a phone), so a context that comes back cannot be refilled in place.
   The honest recovery is a controlled restart: save the spot, mark it as a resume (no welcome card), and reload. stability.noteLoss() already lowered the graphics cap. */
canvas.addEventListener('webglcontextrestored', () => {
  try { saveSpot(); sessionStorage.setItem('cw.glreload', String(Date.now())); } catch (_) { /* optional */ }
  try { actions.toast('The phone paused the graphics. Restarting them where you stood, a little lighter.', 4); } catch (_) { /* before the HUD exists */ }
  setTimeout(() => { try { stability.intentionalReload(); } catch (_) { /* optional */ } location.reload(); }, 700);
});

/* where you stood: saved every few seconds and when the page is hidden; a page the system threw away starts you back there */
let restoredSpot = false;
function saveSpot() {
  try {
    if (!prefs.get('resume') || !controls || !acct || !acct.ready || acct.online) return;          // online players are placed by the server
    if (lastWhere || (under && under.active) || !avatar.character) return;                       // not inside a building or a cave: keep the last outdoor spot
    const p = controls.player; if (!(Math.abs(p.x) < 499 && Math.abs(p.z) < 499)) return;
    saveSession({ x: +p.x.toFixed(2), z: +p.z.toFixed(2), yaw: +controls.yaw.toFixed(3), pitch: +controls.pitch.toFixed(3), char: avatar.character, cam: avatar.cam, uid: 'guest' });
  } catch (_) { /* optional */ }
}
function restoreSpot() {
  if (restoredSpot || !prefs.get('resume') || window.__cwShortcut) return; restoredSpot = true;      // an app shortcut (?go=hotel ...) wins over the saved spot
  const s = loadSession(12 * 3600e3); if (!s || s.uid !== 'guest') return;
  if (controls.blockedXZ(s.x, s.z)) return;                                                          // never put the player inside a wall or a tree
  controls.teleport(s.x, s.z); controls.setLook(s.yaw, s.pitch);
}
document.addEventListener('visibilitychange', () => {
  if (document.hidden) { saveSpot(); stability.hidden(); trimMemory(); }
  else { stability.visible(); restoreAfterHidden(); }
});
window.addEventListener('pagehide', () => { saveSpot(); stability.hidden(); });
window.addEventListener('pageshow', e => { if (e.persisted) { stability.visible(); restoreAfterHidden(); } });

/* one place that hands the tier's numbers to every system (quality.js calls this; `prev` = the settings before, or null) */
function applyQuality(s, prev) {
  const ch = k => !prev || prev[k] !== s[k];
  if (ch('dpr')) { renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, s.dpr)); resize(); }
  if (ch('shadow') || ch('shadowBox')) {
    const on = s.shadow > 0;
    if (sun.castShadow !== on) sun.castShadow = on;
    if (on && sun.shadow.mapSize.x !== s.shadow) { sun.shadow.mapSize.set(s.shadow, s.shadow); if (sun.shadow.map) { sun.shadow.map.dispose(); sun.shadow.map = null; } }
    const b = s.shadowBox, c = sun.shadow.camera; c.left = -b; c.right = b; c.top = b; c.bottom = -b; c.updateProjectionMatrix();
  }
  env.setGrass(s); env.setTerrainDetail(s.terrain);
  if (skyfx) skyfx.setQuality(s); if (rain) rain.setCount(s.rain);
  trees.setQuality(s); leaves.setQuality(s.tier);
  if (window.__cover) window.__cover.setQuality(s);
  if (window.__life) window.__life.setQuality(s);
  npcs.setQuality(s); npcs.setCap(Math.min(npcUser, s.npc));
  if (ch('chars')) { avatar.setDetail(s.chars); if (remote) remote.setDetail(s.chars); }
  if (remote) remote.setCap(s.remotes);
  detail.setScale(s.detail); if (ch('lights')) detail.setPoolSize(s.lights);
  mall.setLevelDist(70 + 60 * s.detail, s.tier < 2 ? 1 : 2); villa.setTankDist(s.tier === 0 ? 15 : s.tier === 1 ? 30 : 60);
  audio.setQuality(s);
  if (hud) hud.setQualityUI(quality ? quality.pick : -1, s.name + (s.sub && s.level >= 0 ? ' −' + s.sub : ''));
}

let skyHudT = 0;
const skyInfo = () => { const m = env.state.sky && env.state.sky.moon; return { date: clock.dateText(), season: AS.seasonName(clock.day), moon: m ? AS.phaseWord(m) + ' · ' + Math.round(m.illum * 100) + '%' : '', moonUp: m ? m.alt > 0 : false, weather: skyWx.label(), speed: clock.speedLabel() }; };
let lastApplied = -99, lastNight = -1, lastDay = -1;
function syncNight(force) {                          // lamps, windows and signs follow env.state.night (dusk, or a storm dark enough)
  const night = env.state.night;
  if (force || Math.abs(night - lastNight) > 0.004) {
    lastNight = night;
    house.setNight(night);                               // lamps come on around dusk
    park.setNight(night); roads.setNight(night); coffee.setNight(night);
    cabins.setNight(night);                               // porch lanterns + window glow
    town.setNight(night); lamps.setNight(night); parkPlay.setNight(night);   // Phase 2: lit windows + signs, every street lamp, the park's new lamps
    if (homes) homes.setNight(night);                     // the lit room inside the house you are standing in
    if (window.__city) window.__city.setNight(night);
    if (hollow) hollow.setNight(night);
    if (beach) beach.setNight(night);
    if (hotel) hotel.setNight(night);
    if (tower) tower.setNight(night);
    if (boards) boards.setNight(night);
    villa.setNight(night);                                // pool, aquarium, LEDs, downlights and windows
    mall.setNight(night);                                 // the big RIVERDALE MALL sign, shop signs and car-park lamps light up
  }
}
function setTime(t, force) {                         // one place that moves the clock
  simT = ((t % 24) + 24) % 24; clock.hour = simT;
  let d = Math.abs(simT - lastApplied); if (d > 12) d = 24 - d;
  if (force || d > 0.003 || clock.day !== lastDay) {   // the sun moves 0.05 degrees in that time: re-light the world only then, not 60 times a second
    lastApplied = simT; lastDay = clock.day;
    env.applyTime(simT, clock.day);
    if (skyfx) skyfx.update(env.state.sky);
    syncNight(force);
  }
  if (force) hud.refresh();
  hud.update(simT, env.state.elevDeg);
}

/* ---------- loading: many short tasks behind a real progress bar, instead of one long freeze ---------- */
const loadBar = $('loadBar'), loadLabel = $('loadLabel');
const LOAD_TOTAL = 122; let loadDone = 0; const loadLog = window.__loadSteps = [];
const breathe = () => new Promise(r => { let done = false; const go = () => { if (!done) { done = true; r(); } }; requestAnimationFrame(() => setTimeout(go, 0)); setTimeout(go, 60); });   // let the bar paint (the timeout covers a hidden tab)
async function step(label, weight, fn) {
  if (loadLabel) loadLabel.textContent = label;
  await breathe();
  const t0 = performance.now(); let r = fn();
  if (r && typeof r.next === 'function' && typeof r.then !== 'function') {          // a generator: run it in slices of about a frame
    let it, t = performance.now();
    while (!(it = r.next()).done) { if (performance.now() - t > 24) { await breathe(); t = performance.now(); } }
    r = it.value;
  } else if (r && typeof r.then === 'function') r = await r;
  loadDone += weight; if (loadBar) loadBar.style.transform = 'scaleX(' + Math.min(1, loadDone / LOAD_TOTAL).toFixed(3) + ')';
  loadLog.push([label, Math.round(performance.now() - t0)]);
  return r;
}
function loadTex(src, opts) {
  return new Promise((resolve, reject) => {
    new THREE.TextureLoader().load(src, t => { Object.assign(t, opts || {}); t.needsUpdate = true; resolve(t); }, undefined, reject);
  });
}
const A = n => 'assets/' + n;
/* the coffee shop signs use Great Vibes / Caveat from Google Fonts: give them a moment to arrive (never block the scene if offline) */
const fontsReady = (document.fonts && document.fonts.load)
  ? Promise.race([Promise.all([document.fonts.load('64px "Great Vibes"'), document.fonts.load('48px "Caveat"'), document.fonts.load('48px "Playfair Display"')]).catch(() => {}), new Promise(r => setTimeout(r, 2500))])
  : Promise.resolve();

async function boot() {
  const sdkP = loadSdk();                                                  // Phase 4: start fetching Firebase now, while the scenery loads (never rejects)
  const [albedo, normal, rough, tuft1, tuft2, tuft3, a1, a2, a3, milky, clouds, skyData] = await step('Unpacking the scenery', 6, () => Promise.all([
    loadTex(A('ground_albedo.jpg')), loadTex(A('ground_normal.jpg')), loadTex(A('ground_rough.jpg')),
    loadTex(A('tuft1_c.jpg')), loadTex(A('tuft2_c.jpg')), loadTex(A('tuft3_c.jpg')),
    loadTex(A('tuft1_a.png')), loadTex(A('tuft2_a.png')), loadTex(A('tuft3_a.png')),
    loadTex(A('milkyway.jpg'), { minFilter: THREE.LinearFilter, generateMipmaps: false, wrapS: THREE.RepeatWrapping }),
    loadTex(A('clouds.png'), { wrapS: THREE.RepeatWrapping, wrapT: THREE.RepeatWrapping }),
    loadSkyData('assets/'),
    fontsReady
  ]));
  env.skyMat.uniforms.uMWTex.value = milky;
  SKYU.uCloudTex.value = clouds;
  clouds.anisotropy = 4;
  skyfx = createSkyFx({ scene, camera, renderer, SKYU, data: skyData });                // the real stars (one draw call) + planets + optional guides
  skyfx.setGuides(clock.guides);
  rain = createRain({ scene, SKYU, wind });
  const coarse = window.matchMedia('(pointer: coarse)').matches;
  await step('Rolling out the hills', 4, () => { env.buildTerrain({ albedo, normal, rough }); env.buildGrass({ tuft1, tuft2, tuft3, a1, a2, a3 }); });   // lake bowl, shore and stream bed are part of the ground
  await step('Building the old house', 4, () => { house = buildHouse({ scene, terrainH }); });
  await step('Laying out the park', 4, () => { park = createParkStructures({ scene, terrainH }); });                 // paths, pergola, benches, bridge, docks, gazebo, lamps, bonfire
  await step('Paving the roads', 3, () => { roads = createRoads({ scene, terrainH }); });                             // tarmac, two stream bridges, lamp posts, fork signpost
  await step('Building the town', 14, () => {                                                                           // streets, civic square, shops, school, church, mosque, ~56 homes, football ground
    town = createTown({ scene, terrainH });
    const dirTo = l => { let best = 1e9, ba = 0; for (let i = 0; i < 16; i++) { const a = i / 16 * Math.PI * 2, d = roadNearest(l.x + Math.cos(a) * 3, l.z + Math.sin(a) * 3); if (d < best) { best = d; ba = a; } } return ba; };
    const fill = extraLamps(town.lamps);
    fill.forEach(l => house.colliders.push({ x0: l.x - 0.15, x1: l.x + 0.15, z0: l.z - 0.15, z1: l.z + 0.15 }));
    lamps = createStreetLights({ scene, lamps: town.lamps.concat(fill), terrainH, dirTo });
  });
  await step('Brewing at The Daily Cup', 5, () => { coffee = createCoffeeShop({ scene, terrainH }); });               // building, patio, car park
  await step('Opening Riverdale Mall', 12, () => { mall = createMall({ scene, terrainH }); });                         // 3 floors, escalators, shops, car park
  await step('Raising the log cabins', 5, () => { cabins = createCabins({ scene, terrainH }); });                      // 12 cabins in the northern woods
  /* NEW CITY is built with everything else, BEFORE the world starts, so nothing that happens later can skip it */
  if (new URLSearchParams(location.search).get('city') !== '0') await step('Raising KOPALA', 4, () => {
    try { window.__city = createCity({ scene, terrainH, colliders: house.colliders }); }
    catch (e) { console.warn('[city] off', e); }
  });
  await step('Waking the mountain', 6, () => {
    mountain = createMountain({ scene, terrainH, colliders: house.colliders });
    peaks = createPeaks({ scene, colliders: house.colliders, coarse: window.matchMedia('(pointer: coarse)').matches });
    hollow = createHollow({ scene, terrainH, colliders: house.colliders, audio });
    beach = createBeach({ scene, terrainH, colliders: house.colliders });
    hotel = createHotel({ scene, terrainH });
    tower = createJokachiTower({ scene, terrainH, eye: EYE, getActor: () => (net && net.user && net.user.uid ? playerActor(net.user) : guestActor()), toast: (t, s) => actions && actions.toast(t, s) });
    house.colliders.push(...hotel.solids);
    boards = createBillboards({ scene, terrainH, colliders: house.colliders });
  });
  await step('Furnishing the Villa', 14, () => { const dev = detectDevice(renderer); villa = buildVilla({ scene, terrainH, lite: dev.touch || dev.software }); });                          // 2 floors, pool, aquarium + sea bunny
  let glb = null, cover = null;
  await step('Fetching the models', 3, async () => { glb = await loadModels(); });
  await step('Planting the trees', 14, () => { trees = createTrees({ scene, terrainH, colliders: house.colliders, coarse, extras: COFFEE_TREES.concat(cabinTreeExtras(coarse), town.treeSpots, northWoodExtras(coarse)), glb });
    if (glb && glb.cover.length) {
      try { cover = createGroundCover({ scene, terrainH, blocked: trees.blocked, models: glb.cover }); window.__cover = cover; if (quality) cover.setQuality(quality.settings || quality.describe()); }
      catch (e) { console.warn('[glb] ground cover failed', e); }
    } });   // trunks join the collision list (and keep out of the lake / stream / park props)
  await step('Filling the lake', 5, () => {
    leaves = createLeaves({ scene, trees, terrainH, coarse });
    nature = createParkNature({ scene, terrainH, docks: park.docks, bridge: park.bridge });   // boulders, lily pads, reeds, shrubs, ducks
    water = createWater({ scene, terrainH });
    parkPlay = createParkPlay({ scene, terrainH });                                           // Phase 2 park upgrade: playground, picnic shelters, flower beds, kiosk, more lamps
  });
  house.colliders.push(...park.colliders, ...nature.colliders, ...roads.colliders, ...coffee.colliders, ...cabins.colliders, ...town.colliders, ...parkPlay.colliders);
  /* what the player walks on / into: the house + the park together */
  world = {
    colliders: house.colliders, spawn: villa.spawn, deckAt: (x, z) => park.deckAt(x, z) || roads.deckAt(x, z),
    tooSteep: (x0, z0, x1, z1) => tooSteep((x, z) => walkHeight(terrainH(x, z), x, z), x0, z0, x1, z1),
    blockedAt: (x, z, fy) => hotel.blockedAt(x, z, fy) || tower.blockedAt(x, z, fy) || mall.blockedAt(x, z, fy) || villa.blockedAt(x, z, fy), drift: (x, z, fy, dt) => mall.drift(x, z, fy, dt),
    floorAt: (x, z, fy) => {
      if (under && under.active) return under.layer.floorAt(x, z);                // under the mountain
      const ho = hotel.floorAt(x, z, fy); if (ho !== null) return ho;           // hotel: 4 floors, stairs, lift, pool
      const jt = tower.floorAt(x, z, fy); if (jt !== null) return jt;           // JOKACHI TOWER: 26 levels, stairs, lift
      if (lakeFQ(x, z) < 1) return walkHeight(terrainH(x, z), x, z);                // the mountain lake: wade, then float
      const m = mall.floorAt(x, z, fy); if (m !== null) return m;                // the mall (several floors, escalators)
      const vi = villa.floorAt(x, z, fy); if (vi !== null) return vi;              // the villa (two floors, stair, deck)
      const f = park.floorAt(x, z); if (f !== null) return Math.max(f, terrainH(x, z));
      const b = roads.floorAt(x, z); if (b !== null) return b;                     // bridge decks
      const c = coffee.floorAt(x, z); if (c !== null) return c;                    // coffee shop floor + patio
      const hm = homes ? homes.floorAt(x, z) : null; if (hm !== null) return hm;    // the town house you are standing in (Phase 4)
      const cb = cabins.floorAt(x, z); if (cb !== null) return cb;                 // cabin floors, porches and steps
      return house.floorAt(x, z);
    }
  };
  await step('Waking the residents', 8, () => {
    fx = createSplashFX({ scene, camera, stage, water });
    fx.setWaterProfile(L => waterY(L));
    ambience = createAmbience({ audio, wind, camera, trees, mall, villa, coffee, hotel, getElev: () => env.state.elevDeg, getRain: () => skyWx.out.rain, eye: EYE });
    const onWater = ev => { ev.time = elapsed; fx.splash(ev); ambience.splash(ev); };
    controls = createControls({ stage, camera, terrainH, house: world, water, onWater, onRunChange: on => hud.setRun(on) });
    window.__onWater = onWater;
    resize();
    hud = createHud({ phaseName: env.phaseName, onScrub: t => setTime(t, true), onQuality: i => quality.choose(i), audio,
      sky: { dayLengths: DAY_LENGTHS, dayMinutes: clock.dayMinutes, calendar: clock.calendar, guides: clock.guides,
             onDayLength: m => { clock.setDayMinutes(m); hud.setSky(skyInfo()); },
             onCalendar: k => { clock.setCalendar(k); setTime(clock.hour, true); hud.setSky(skyInfo()); },
             onGuides: on => { clock.setGuides(on); skyfx.setGuides(on); },
             onWeather: m => skyWx.set(m, false) } });
    if (controls.coarse) hud.setHint('Drag anywhere to look &middot; use the stick (left) to walk &middot; gear = settings, sound and places');
    else hud.setHint('Click once, then slide your finger on the trackpad to look &middot; W A S D to walk &middot; Shift runs &middot; H = your home (Shift+H inside) &middot; F = wave &middot; Enter = chat &middot; B = log cabins &middot; T = the town &middot; N = KOPALA City &middot; O = Samfya Beach &middot; I = the hotel &middot; Z = use what is next to you &middot; L = actions &middot; Space = jump &middot; U = the mountain &middot; Y = The Hollow &middot; 1 / 2 / 3 = Follow / Eye / Side camera &middot; X = change character &middot; J = on-screen joystick &middot; Esc frees the cursor &middot; gear = settings');

    quality = createQuality({ renderer, apply: applyQuality, cap: () => stability.cap, onChange: st => stability.beat(st.level, 0) });
    avatar = createAvatar({ scene, camera, stage, controls, hud, detail: quality.TIERS[Math.max(0, Math.floor(quality.level / 3))].chars, deferSelect: true, onMore: () => { if (acct && acct.online) acct.openProfile(); } });   // Bunny / Penguin characters + Follow / Eye / Side camera
    /* the residents: 30 penguins + 30 rabbits from the Cast file (how many get a 3D body at once comes from the quality tier, capped by the setting; all 60 are always simulated) */
    const NPC_KEY = 'penguinsworld.npc.v1', npcSel = $('npcMode');
    try { const v = parseInt(localStorage.getItem(NPC_KEY), 10); if (!isNaN(v)) npcUser = v; } catch (_) {}
    npcs = createNpcs({ scene, camera, stage, terrainH, world, water, cabins: { list: cabins.list.concat(town.homes) }, townPlaces: town.places, mall, villa, controls, quality: Math.min(npcUser, 12) });
    if (npcSel) { npcSel.value = String(npcUser); if (npcSel.value !== String(npcUser)) npcSel.value = '99'; npcSel.addEventListener('change', () => { npcUser = parseInt(npcSel.value, 10); npcs.setCap(Math.min(npcUser, quality.settings.npc)); try { localStorage.setItem(NPC_KEY, String(npcUser)); } catch (_) {} }); }
    minimap = createMinimap({ terrainH, trees, getPlayer: () => controls.player, getYaw: () => controls.yaw, getNpcs: () => npcs.ready ? npcs.list() : [], getRemotes: () => remote ? remote.list() : [] });
    hud.onRun = () => controls.toggleRun();
    weather.mountHud();
  });

  /* small things stop being drawn when they are too far to see; real lights become a small shared pool */
  await step('Tidying up', 3, () => {
    [house, park, roads, coffee, cabins, villa, nature, parkPlay].forEach(m => { if (m && m.group) detail.register(m.group); });
    detail.register(town.group, { k: 55, k2: 800, minDist: 40, core: 70, far: 380 });   // the town is merged per 72 m cell: small trim goes at distance, walls + roofs stay
    /* the GLB houses (houses_v1.glb, townbuild.upgradeHouses) arrive after the world is playable and replace the code-built shells; on any failure the old houses stay */
    town.upgradeHouses().then(r => { detail.register(r.group, { k: 55, k2: 800, minDist: 40, core: 70, far: 380 }); console.log('[houses] GLB houses in:', r.houses, 'houses,', r.meshes, 'meshes'); }).catch(e => console.warn('[houses] kept the code-built houses:', e && e.message || e));
    detail.register(mall.group, { k: 45, k2: 650, minDist: 24, core: 16 });       // the mall is ~700 meshes: be stricter with it
    const pn = scene.children.find(c => c.name === 'parkNature');
    if (pn) pn.children.forEach(m => { if (m.isInstancedMesh && m.count * (m.geometry.index ? m.geometry.index.count : m.geometry.attributes.position.count) / 3 > 3000) detail.registerInstanced(m, 75); });
    mall.group.traverse(m => { if (m.isInstancedMesh && !m.userData.dynamic && m.count > 20) detail.registerInstanced(m, 110); });   // parked cars
    detail.adopt(scene);
  });

  /* ---------------- Phase 4: homes, other players, accounts ---------------- */
  await step('Opening the front doors', 3, async () => {
    net = createNet({ sdk: await sdkP });
    homes = createHomes({ scene, homes: town.homes, cabinList: cabins.list, colliders: house.colliders, detail });
    remote = createRemote({ scene, net, getPlayer: () => controls.player, detail: quality.TIERS[Math.max(0, Math.floor(quality.level / 3))].chars });
  under = createUnderworld({ surface: scene, camera, controls, audio, movers: [avatar.object, remote.group] });
  world.layer = under.layer;
  });
  /* quick trips: the park is ~200 m from the house */
  /* YOUR house is the Expensive House (the Villa). H = its front garden, Shift+H = inside the hall. The big house in the middle of the map is still there to visit (G). */
  function goHouse(inside) {                                                          // online: YOUR chosen home (the Villa only for the two owners); offline: the Villa as before
    const prof = acct && acct.online ? acct.profile : null;
    if (prof && prof.house !== 'main') { const sp = homes.spawnFor(prof.house, !!inside); if (sp) { controls.teleport(sp.x, sp.z); controls.setLook(sp.yaw, sp.pitch); return; } }
    const sp = inside ? villa.spawnInside : villa.spawn; controls.teleport(sp.x, sp.z); controls.setLook(sp.yaw, sp.pitch);
  }
  function goOldHouse() { controls.teleport(house.spawn.x, house.spawn.z); controls.setLook(house.spawn.yaw, house.spawn.pitch); }
  function goPark() {
    const a = park.bridge ? SPUR.a : SPUR.a, b = SPUR.b, dx = a.x - b.x, dz = a.z - b.z, l = Math.hypot(dx, dz), x = b.x + dx / l * 9, z = b.z + dz / l * 9;
    controls.teleport(x, z); controls.setLook(Math.atan2(-(LC.x - x), -(LC.z - z)), -0.03);
  }
  function goMall() { const sp = mall.spawn; controls.teleport(sp.x, sp.z); controls.setLook(sp.yaw, sp.pitch); }
  function mallAt(lv = 0, lx = 0, lz = 26) { const sp = mall.levelSpawn(lv, lx, lz); controls.teleport(sp.x, sp.z, sp.y); controls.setLook(sp.yaw, sp.pitch); }
  let cabinIdx = -1;
  function goCabin(i) {                                                              // jump to a cabin's front steps (no argument = the next one)
    cabinIdx = i === undefined ? (cabinIdx + 1) % cabins.list.length : ((i % cabins.list.length) + cabins.list.length) % cabins.list.length;
    const sp = cabins.list[cabinIdx].spawn; controls.teleport(sp.x, sp.z); controls.setLook(sp.yaw, sp.pitch);
  }
  function goVilla(inside) { if (homes.villaLocked) { if (acct) acct.addChatLine('·', 'The Villa is private. Its gate is shut to everyone but its owners.'); return; } const sp = inside ? villa.spawnInside : villa.spawn; controls.teleport(sp.x, sp.z); controls.setLook(sp.yaw, sp.pitch); }
  function goTown() { const sp = town.spawn; controls.teleport(sp.x, sp.z); controls.setLook(sp.yaw, sp.pitch); }
  function goCoffee() { controls.teleport(coffee.spawn.x, coffee.spawn.z); controls.setLook(coffee.spawn.yaw, coffee.spawn.pitch); }
  /* the court in front of JOKACHI TOWER, between its canopy and FIN TOWER's podium, facing the door (it used to drop you inside FIN TOWER's footprint) */
  function goCity() { controls.teleport(CITY_SPAWN.x, CITY_SPAWN.z); controls.setLook(0, 0.08); }   // mid-court, facing JOKACHI's door (cityplan.js)
  function goMountain() { const sp = mountain.spawn; controls.teleport(sp.x, sp.z); controls.setLook(sp.yaw, sp.pitch); }
  function goHollow() { const sp = hollow.spawn; controls.teleport(sp.x, sp.z); controls.setLook(sp.yaw, sp.pitch); }
  function goBeach() { controls.teleport(beach.spawn.x, beach.spawn.z); controls.setLook(beach.spawn.yaw, beach.spawn.pitch); }
  function goHotel() { controls.teleport(hotel.spawn.x, hotel.spawn.z); controls.setLook(hotel.spawn.yaw, hotel.spawn.pitch); }
  [['goHotel', goHotel], ['goBeach', goBeach], ['goCity', goCity], ['goMountain', goMountain], ['goHollow', goHollow]].forEach(([id, go]) => document.getElementById(id).addEventListener('click', e => { e.stopPropagation(); go(); stage.focus({ preventScroll: true }); }));
  document.getElementById('goTown').addEventListener('click', e => { e.stopPropagation(); goTown(); stage.focus({ preventScroll: true }); });
  document.getElementById('goCabin').addEventListener('click', e => { e.stopPropagation(); goCabin(); stage.focus({ preventScroll: true }); });
  document.getElementById('goCoffee').addEventListener('click', e => { e.stopPropagation(); goCoffee(); stage.focus({ preventScroll: true }); });
  document.getElementById('goMall').addEventListener('click', e => { e.stopPropagation(); goMall(); stage.focus({ preventScroll: true }); });
  document.getElementById('goHouse').addEventListener('click', e => { e.stopPropagation(); goHouse(false); stage.focus({ preventScroll: true }); });
  document.getElementById('goPark').addEventListener('click', e => { e.stopPropagation(); goPark(); stage.focus({ preventScroll: true }); });
  window.addEventListener('keydown', e => {
    if (/^(INPUT|SELECT|TEXTAREA)$/.test((document.activeElement || {}).tagName || '')) return;
    if (e.code === 'KeyP') goPark(); else if (e.code === 'KeyH') goHouse(e.shiftKey); else if (e.code === 'KeyG') goOldHouse(); else if (e.code === 'KeyC') goCoffee(); else if (e.code === 'KeyK') goMall(); else if (e.code === 'KeyB') goCabin(); else if (e.code === 'KeyV') goVilla(false); else if (e.code === 'KeyT') goTown(); else if (e.code === 'KeyN') goCity(); else if (e.code === 'KeyO') goBeach(); else if (e.code === 'KeyI') goHotel(); else if (e.code === 'KeyU') goMountain(); else if (e.code === 'KeyY') goHollow(); else if (e.code === 'KeyF' && avatar.character && avatar.character !== 'camera') avatar.wave(2.6);
  });

  debug = createDebug({ renderer, budgets: PERF_BUDGET, getTier: () => { const s = quality.settings || {}; return { name: s.name || '?', dpr: +renderer.getPixelRatio().toFixed(2), level: quality.level, auto: quality.adaptive }; }, getAudio: () => audio.state() });
  /* ---------------- Phase 4: accounts, the shared world, other players ---------------- */
  const ownerBox = $('ownerClock');
  let offChat = null;
  acct = createAccounts({
    net, avatar, homes, host: stage, chipHost: $('setAccount'), getPlayer: () => controls.player,
    shouldResumeSolo: () => stability.crashedNow || glReloaded,
    onSolo: () => { stage.dataset.online = '0'; goOffline(); restoreSpot(); },
    onOnline: (prof, isNew) => goOnline(prof, isNew),
    onSignedOut: () => goOffline(),
    onHome: prof => { const at = under.surfaceSpot() || controls.player; net.savePosition(at.x, at.z, true); acct.addChatLine('·', 'Saved. Press H to walk home.'); },
    onWorldEdit: ({ dayMinutes, hour }) => net.setWorld({ dayMinutes, anchorHour: hour, anchorDay: clock.day })
  });
  const refreshOwner = acct.ownerClockUi(ownerBox, () => ({ hour: clock.hour }));
  /* ---------------- things to do (actions.js) ---------------- */
  const cafe = coffeeToWorld(0, 9);
  actions = createActions({
    stage, controls, avatar, water, hotel, net, remote, acct, audio,
    coffeeAt: [{ x: cafe.x, z: cafe.z, y: terrainH(cafe.x, cafe.z), r: 4.5, kind: 'coffee', label: 'Order a coffee' }],
    onSplash: ev => window.__onWater(ev), isShared: () => shared.on, setClock: h => { clock.hour = h; setTime(h, true); },
    renderPhoto: () => { renderer.render(under.active ? under.scene : scene, camera); return renderer.domElement.toDataURL('image/png'); },
    openChat: () => acct.openChat()
  });
  inventory = createInventory({ getSlot: () => (net.user && net.user.uid) || 'guest', takeLegacy: slot => quests.takeLegacy(slot) });   // owns the kwacha; the journal pays into it
  quests = createQuests({ money: inventory.money, scene, terrainH, controls, host: stage, colliders: house.colliders, getPose: () => { const p = actions.pose(); return p ? p.code : 0; }, getName: () => (acct.profile && acct.profile.name) || '', toast: (t, s) => actions.toast(t, s), getSlot: () => (net.user && net.user.uid) || 'guest' });
  window.__quests = quests; window.__terrainH = terrainH; window.__inventory = inventory;
  inventory.on('money', () => quests.repaint());
  /* the kwacha on the clock card: what you hold now, and (in the details) everything you have ever earned */
  const paintMoney = () => { const m = inventory.money; hud.setMoney(m.balance(), m.stats().earned); };
  inventory.on('money', paintMoney); inventory.on('slot', paintMoney); paintMoney();
  let fpsEma = 0;
  const perfInfo = () => {
    const d = quality.describe(), cs = quality.settings || {}, inf = renderer.info; let aa = false; try { aa = !!renderer.getContextAttributes().antialias; } catch (_) { /* optional */ }
    return {
      device: d.device.why + ' · ' + (d.device.cores || '?') + ' cores', fps: Math.round(fpsEma), fpsCap: prefs.get('fps') === '30', capped: stability.cap !== null,
      graphics: (cs.name || '?') + ' (level ' + quality.level + ') · ' + renderer.getPixelRatio().toFixed(2) + '× · shadows ' + (cs.shadow > 0 ? 'on' : 'off') + ' · edges ' + (aa ? 'smoothed' : 'standard'),
      calls: inf.render.calls, tris: inf.render.triangles, textures: inf.memory.textures, geometries: inf.memory.geometries,
      heapMB: performance.memory ? Math.round(performance.memory.usedJSHeapSize / 1048576) : 0, stability: stability.describe(),
      standalone: matchMedia('(display-mode: standalone)').matches || navigator.standalone === true
    };
  };
  const settings = createSettings({ stage, hud, quality, prefs, stability, audio, getInfo: perfInfo, toast: (t, secs) => actions.toast(t, secs) });
  window.__cw = { setSuspended, suspended: () => Array.from(suspendedBy), settings, prefs, stability, saveSpot, restoreSpot, trimMemory, restoreAfterHidden, perfInfo, glLost: () => glLost, fps: () => fpsEma };
  setInterval(() => { if (document.hidden && acct.online) net.heartbeat(); }, 10000);

  /* ---------------- Phase 5: talk to a resident ---------------- */
  talk = createTalk({
    net, npcs, host: stage, audio, workerUrl: NPC_WORKER_URL,
    getPlayer: () => controls.player, getYaw: () => controls.yaw,
    getWorld: () => { const m = String(skyWx.mood || 'clear').replace(/^manual:/, ''); return { hour: simT, weather: m === 'thunderstorm' ? 'storm' : m === 'fair' ? 'clear' : m, place: (whereEl.textContent || '').slice(0, 48), playerName: acct.profile && acct.profile.name || (net.user && net.user.name) || 'Traveller', playerSpecies: /bunny/.test(avatar.character || '') ? 'bunny' : 'penguin' }; },
    isBlocked: () => !acct.ready || acct.busy || !(document.getElementById('charSelect') || { hidden: true }).hidden
  });
  /* ---------------- Gameplay Phase 1: Universal Interaction Framework (interact.js) ---------------- */
  interact = createInteractions({ host: stage, controls, getYaw: () => controls.yaw, audio, toast: (t, s) => actions.toast(t, s),
    isBlocked: () => !acct.ready || acct.busy || !(document.getElementById('charSelect') || { hidden: true }).hidden });
  interact.services.quests = quests;
  tower.attach(interact);
  dialogue = createDialogue({ talk, npcs, I: interact, getWorld: () => talk.world ? talk.world() : {}, getPlayer: () => controls.player, getPlayerName: () => (acct.profile && acct.profile.name) || (net.user && net.user.name) || 'Traveller', uid: () => (net.user && net.user.uid) || 'solo', services: interact.services, toast: (t, s) => actions.toast(t, s) });
  interact.services.dialogue = dialogue; window.__dialogue = dialogue;
  window.__interact = interact; window.__npcs = npcs; window.__homes = homes; window.__actions = actions; window.__talk = talk;
  wireWorldInteractions({ I: interact, actions, talk, npcs, homes, controls, getYaw: () => controls.yaw, underActive: () => !!(under && under.active) });
  /* ---------------- Gameplay Phase 3: Inventory and Money ---------------- */
  economy = createEconomy({ I: interact, inv: inventory, actions, dialogue, controls, host: stage, toast: (t, s) => actions.toast(t, s), worldSpots: allShopSites(terrainH), underActive: () => !!(under && under.active) });
  actions.setOnCatch(economy.caught); window.__shops = economy;
  /* ---------------- Gameplay Phase 4: Quests and Exploration ---------------- */
  questWorld = createQuestWorld({ I: interact, journal: quests, dialogue, inventory, controls, under, npcs, host: stage, toast: (t, s) => actions.toast(t, s), getSlot: () => (net.user && net.user.uid) || 'guest' });
  window.__questlog = questWorld;

  net.onProfiles(map => { const c = new Map(); map.forEach(p => { if (p && typeof p.house === 'string' && typeof p.name === 'string') c.set(p.house, p.name); }); homes.setClaims(c); });
  net.onWorld(w => { shared.world = cleanWorld(w); });
  function goOnline(prof, isNew) {
    stage.dataset.online = '1';
    if (!shared.on) { shared.localMin = clock.dayMinutes; shared.on = true; }
    skyWx.setShared(true); hud.setShared(true); remote.setCap(quality.settings.remotes);
    homes.setVillaLocked(!net.user.owner); net.startPresence(); refreshOwner();
    const ok = v => Number.isFinite(v) && Math.abs(v) <= 499;
    /* the whole map was rearranged: a spot saved before that could be inside a building now, so start those players at home */
    const MAP_MOVED = Date.UTC(2026, 11, 5), fresh = Number(prof.updatedAt) > MAP_MOVED;
    let sp = null;
    if (!isNew && fresh && ok(prof.lastX) && ok(prof.lastZ) && (net.user.owner || !homes.insideVilla(prof.lastX, prof.lastZ))) sp = { x: prof.lastX, z: prof.lastZ, yaw: controls.yaw, pitch: 0 };
    if (!sp) goHouse(false); else { controls.teleport(sp.x, sp.z); }
    if (offChat) offChat();
    offChat = net.onChat(m => { const mine = net.user && m.uid === net.user.uid; acct.addChatLine(String(m.name || 'Friend'), m.text, mine); if (!mine) remote.say(m.uid, m.text); });
    window.addEventListener('pagehide', () => { if (acct.online) { const at = under.surfaceSpot() || controls.player; net.savePosition(at.x, at.z, true); } }, { once: true });
  }
  function goOffline() {
    stage.dataset.online = '0'; if (offChat) { offChat(); offChat = null; }
    if (remote) remote.clear(); if (homes) homes.setVillaLocked(false);
    if (shared.on) { shared.on = false; clock.dayMinutes = shared.localMin || clock.dayMinutes; clock.setCalendar(clock.calendar); skyWx.setShared(false); hud.setShared(false); setTime(clock.hour, true); }
    refreshOwner(); pub.a = -1;
  }

  quality.start();
  setTime(simT, true);
  controls.update(0);
  await step('Sharpening the ground', 5, () => env.terrainWarm(controls.player));
  await step('Painting the far trees', 4, () => { trees.bakeImpostors(renderer, quality.tier === 0 ? 64 : 128); trees.update(1, 0, camera.position); });
  await step('Opening your eyes', 4, () => { avatar.update(0, 0); detail.update(1, camera.position); env.update(0, camera.position, 0); renderer.compile(scene, camera); });

  let last = performance.now(), frames = 0, lastRender = 0;
  function frame(now) {
    if (suspendedBy.size) { last = now; needResync = true; requestAnimationFrame(frame); return; }           // phone held upright / graphics lost: nothing moves, nothing draws
    const gap = frameGapMs(prefs.get('fps'));
    if (gap && now - lastRender < gap) { requestAnimationFrame(frame); return; }                          // Settings > Display > Frame rate: 30
    lastRender = now;
    if (needResync) { last = now; needResync = false; }                                                    // coming back from a pause: no time jump
    const raw = (now - last) / 1000, dt = Math.min(0.1, raw); last = now; elapsed += dt;
    if (raw > 0 && raw < 1) fpsEma = fpsEma ? fpsEma * 0.94 + (1 / raw) * 0.06 : 1 / raw;
    if (shared.on) {                                  // online: one clock, one date, one sky for everybody (the server's time, not mine)
      const sv = net.serverNow(), wt = worldTime(shared.world, sv);
      clock.dayMinutes = shared.world.dayMinutes; clock.day = wt.day; setTime(wt.hour);
      if ((shared.wxT -= dt) <= 0) { shared.wxT = 1; skyWx.follow(weatherAt(shared.world, sv)); }
    } else if (!hud.paused) { clock.tick(dt, hud.speed); setTime(clock.hour); }
    weather.update(dt, elapsed);                     // sets wind direction + strength for everything below
    { const w = skyWx.update(dt);                   // sky mood: cloud, rain, storms, lightning (Phase 3)
      if (env.applyWeather(w)) syncNight(false);
      const indoor = ambience.indoorAmount();
      rain.set(w.rain, indoor, 1 - 0.8 * env.state.night); rain.update(camera.position);
      skyfx.frame(dt, camera.position);
      if ((skyHudT -= dt) <= 0) { skyHudT = 0.5; hud.setSky(skyInfo()); } }
    tower.update(dt, elapsed, controls.player, camera.position);   // before the controls: the lift car carries the player, the doors answer to where they stand
    controls.update(dt);
    actions.update(dt); if (interact) interact.update(dt); avatar.setPose(actions.pose()); if (quests) quests.update(dt, elapsed); if (questWorld) questWorld.update(dt); if (inventory) inventory.update(dt);
    avatar.update(dt, elapsed);                      // places the character, then moves the camera for Follow / Eye / Side
    npcs.update(dt, { hours: simT, sph: clock.daySeconds / 24 / Math.max(0.1, hud.speed), paused: hud.paused, player: controls.player });
    homes.update(dt, controls.player);
    talk.update(dt);
    if (acct.online && acct.ready) {
      const pl = controls.player;
      if (!under.active && homes.villaLocked && homes.insideVilla(pl.x, pl.z)) { const e = homes.evict(); controls.teleport(e.x, e.z); controls.setLook(e.yaw, 0); }
      pub.t += dt;
      const ps = actions.pose(), at = ps && ps.anchor ? ps.anchor : null;
      const a = ps ? ps.code : avatar.waving ? 3 : avatar.moving > 0.5 ? (pl.running ? 2 : 1) : 0, mx = at ? at.x : pl.x, mz = at ? at.z : pl.z;
      if ((pub.t > 0.1 && (Math.hypot(mx - pub.x, mz - pub.z) > 0.12 || Math.abs(avatar.heading - pub.yaw) > 0.06 || a !== pub.a)) || pub.t > 2) {
        pub.t = 0; pub.x = mx; pub.z = mz; pub.yaw = avatar.heading; pub.a = a;
        net.publish({ x: mx, z: mz, y: at ? at.y : pl.y - EYE, yaw: avatar.heading, a });
      }
      { const sp = under.surfaceSpot() || pl; net.savePosition(sp.x, sp.z); }
    }
    remote.update(dt, elapsed);
    minimap.update(dt);
    env.update(elapsed, camera.position, dt);
    water.update(elapsed, wind.strength);
    house.update(elapsed);
    villa.update(elapsed, dt, controls.player);
    mall.update(dt, elapsed, controls.player);
    { const pl = controls.player, fy = pl.y - EYE, wh = mall.where(pl.x, pl.z, fy), vh = wh ? '' : villa.where(pl.x, pl.z, fy), tw = tower.where(pl.x, pl.z, fy), ht = tw ? '' : hotel.where(pl.x, pl.z, fy), he = wh || vh || ht || tw ? null : homes.whereIs(pl.x, pl.z), hn = he ? homes.name(he) : tw ? tower.name + ' · ' + tw : ht ? hotel.name + ' · ' + ht : '', key = wh ? 'm' + wh : vh ? 'v' + vh : hn ? 'h' + hn : '';
      if (key !== lastWhere) { lastWhere = key; whereEl.textContent = wh ? MALL_NAME + ' · ' + wh : vh ? (acct.online && !(net.user && net.user.owner) ? 'THE VILLA · ' : 'YOUR HOUSE · ') + vh : hn; whereEl.classList.toggle('on', !!key); } }
    park.update(elapsed, dt);
    nature.update(elapsed);
    fx.update(dt, elapsed);
    trees.update(dt, elapsed, camera.position);
    if (window.__cover) window.__cover.update(camera.position);
    if (window.__life) window.__life.update(dt, camera.position, controls.player);
    if (window.__city) window.__city.update(camera.position);
    mountain.update(elapsed);
    peaks.update(elapsed, dt, controls.player);
    hollow.update(dt, elapsed, camera.position);
    beach.update(camera.position);
    hotel.update(dt, elapsed, controls.player, camera.position);
    boards.update(camera.position);
    leaves.update(dt, elapsed, camera.position);
    detail.update(dt, camera.position);
    under.update(dt, elapsed);                       // cave mouths on the surface; everything that moves below
    if (!under.active) ambience.update(dt, elapsed, controls.player);
    /* the sun's shadow box travels with the player (snapped to a 3 m grid so shadows don't shimmer) */
    { const pl = controls.player, sd = SKYU.uSunDir.value, sx = Math.round(pl.x / 3) * 3, sz = Math.round(pl.z / 3) * 3, sy = pl.y - EYE;
      sun.target.position.set(sx, sy, sz); sun.position.set(sx + sd.x * 200, sy + sd.y * 200, sz + sd.z * 200); }
    renderer.render(under.active ? under.scene : scene, camera);
    debug.frame(dt);
    /* with the 30 fps cap an on-time frame is "60 fps worth" of headroom to the governor; a late frame counts by how late it was */
    if (frames > 4) quality.frame(gap ? (raw * 1000 <= gap * 1.25 ? 1 / 60 : raw - gap / 1000 + 1 / 60) : raw);              // the governor watches real frame times (not while the first frames compile)
    if (++frames === 2) {
      hud.ready(); window.__meadowReady = true;
      if (stab.crashedNow) { try { actions.toast('The phone closed the game to free memory. It is lighter now, and picks up where you were.', 5); } catch (_) { /* optional */ } }
    }
    requestAnimationFrame(frame);
  }
  requestAnimationFrame(frame);
  setInterval(() => { if (!document.hidden) { stability.beat(quality.level, 4); quality.enforceCap(); } }, 4000);
  setInterval(() => { if (!document.hidden && !suspendedBy.size) saveSpot(); }, 5000);
  acct.start();                                                    // the welcome card (Google / guest / just me); the world is already running behind it

  /* small console API: meadow.setTime(19.2), meadow.setQuality(2), meadow.pause(true), meadow.wind(90, 1.5), meadow.weather('windy'), meadow.sound(false) */
  window.meadow = {
    /* Phase 3: meadow.sky.find('Canopus' | 'moon' | 'Venus' | 'sun') -> alt/az now · .weather('storm') · .strike(900) · .date(2026, 12, 21) · .dayMinutes(12) · .guides(true) · .info() */
    sky: {
      find: n => skyfx.find(n), weather: (m, instant) => skyWx.set(m, instant), strike: d => skyWx.strikeNow(d), guides: on => { clock.setGuides(on !== false); skyfx.setGuides(clock.guides); },
      date: (y, m, d) => { clock.day = AS.dayNumber(y, m, d); setTime(clock.hour, true); hud.setSky(skyInfo()); },
      dayMinutes: m => { clock.setDayMinutes(m); hud.setSky(skyInfo()); },
      info: () => Object.assign({ sun: env.state.sky.sun.alt, moon: env.state.sky.moon.alt, wx: Object.assign({}, skyWx.out), mood: skyWx.mood, stars: skyfx.stats(), rainStreaks: rain.count }, skyInfo())
    },
    setTime: t => setTime(t, true), pause: p => hud.setPaused(p !== false),
    setQuality: i => quality.choose(i, { remember: false }),          // -1 Auto · 0 Low · 1 Medium · 2 High (the ceiling; the governor may still step below it)
    governor: on => quality.setAdaptive(on !== false, { remember: false }), qualityInfo: () => quality.describe(), qualityLevel: l => quality.setLevel(l),
    wind: (deg, strength) => weather.manual(deg, strength),          // pins the wind by hand
    weather: m => weather.set(m),                                     // 'calm' | 'mild' | 'windy' | 'auto'
    sound: on => audio.setMuted(on === false), volume: (bus, v) => audio.setVolume(bus, v), audio, zones: () => ambience.zones(),
    leaves: () => leaves.stats(),
    look: (y, p) => controls.setLook(y, p),
    teleport: (x, z, y) => controls.teleport(x, z, y),
    map: b => minimap.setBig(b !== false), panel: o => hud.setPanel(o !== false), run: o => controls.toggleRun(o),
    villa: inside => goVilla(inside), park: () => goPark(), home: inside => goHouse(inside), oldHouse: () => goOldHouse(), coffee: () => goCoffee(), town: () => goTown(), mall: () => goMall(), cabin: i => goCabin(i), cabins: () => cabins.list, mallAt: (lv, lx, lz) => mallAt(lv, lx, lz),
    splash: (type = 'enter', power = 1) => {                       // test: splash in front of you ('enter' | 'step' | 'exit')
      const p = controls.player, fx_ = -Math.sin(controls.yaw) * 1.2, fz_ = -Math.cos(controls.yaw) * 1.2, x = p.x + fx_, z = p.z + fz_;
      window.__onWater({ type, x, z, y: water.surfaceY(x, z), depth: 0.3, power, run: power > 0.9, speed: 3 }); controls.kick(power * 0.8);
    },
    waterDepth: (x, z) => water.depthAt(x, z),
    player: controls.player, avatar, npcs,
    perf: () => debug.snapshot(), perfReset: () => debug.reset(), debugOverlay: on => debug.setOverlay(on),
    stats: () => ({ town: town.stats(), lamps: lamps.count, quality: quality.describe(), terrain: env.terrainStats(), trees: trees.stats(), glb: glbStatus(), cover: window.__cover ? window.__cover.stats() : null, detail: detail.stats(), audio: audio.state(), load: loadLog }),
    clock: () => simT, quality: () => quality.tier,
    renderOnce: () => renderer.render(scene, camera),
    net, remote, homes, acct, talk,
    debug: { villa, scene, camera, house, env, trees, leaves, park, nature, water, fx, controls, roads, coffee, mall, cabins, detail, renderer, town, lamps, parkPlay }
  };
  window.penguin = window.chiloz = window.meadow;
  if (window.__city) window.meadow.city = () => window.__city.stats();
  window.meadow.falls = () => { controls.teleport(peaks.spawn.x, peaks.spawn.z); controls.setLook(peaks.spawn.yaw, peaks.spawn.pitch); }; window.meadow.peaks = peaks; window.meadow.caves = under; window.meadow.mountain = () => goMountain(); window.meadow.hollow = () => goHollow(); window.meadow.newCity = () => goCity(); window.meadow.beach = () => goBeach(); window.meadow.hotel = () => goHotel(); window.meadow.hotelApi = hotel; window.meadow.tower = tower; window.meadow.controls = controls; window.meadow.actions = actions;
  /* animals arrive after the world is playable, so they never slow the start */
  if (new URLSearchParams(location.search).get('animals') !== '0') {
    try {
      const c0 = cabins.list[0].spawn, c1 = cabins.list[cabins.list.length - 1].spawn, old = house.spawn;
      const at = (p, dx, dz, n) => Array.from({ length: n }, () => ({ x: p.x + dx, z: p.z + dz }));
      window.__life = createWildlife({ scene, terrainH, blocked: (x, z) => trees.blocked(x, z) || wildNoWalk(x, z), colliders: house.colliders, herds: {
        cow: at(c0, 16, 14, 3).concat(at(old, 26, 22, 3)),
        bull: at(c0, 22, 6, 1),
        donkey: at(c1, 12, 14, 2).concat(at({ x: -145, z: 206 }, 0, 0, 2)),
        dog: at(c0, -8, 10, 1).concat(at(c1, -10, 8, 1), at(old, -10, 14, 1), at({ x: -195, z: 120 }, 0, 0, 1), at(villa.spawn, 6, 14, 1))
      } });
      window.__life.setQuality(quality.settings);
      window.meadow.animals = () => Object.assign(window.__life.stats(), { list: window.__life.list() });
    } catch (e) { console.warn('[wildlife] off', e); }
  }                  // same console API under the old and the new name
}
watchForUpdates();
boot().catch(err => {
  console.error(err);
  if (loadLabel) loadLabel.textContent = 'Chiloz World could not start. Serve this folder over http (e.g. python3 -m http.server) and reload.';
});
