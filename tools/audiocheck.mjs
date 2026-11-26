#!/usr/bin/env node
/* ==========================================================================
   tools/audiocheck.mjs — offline audio check for Chiloz World (nobody has to listen for it to run).

   It opens a blank page on the game's own modules in headless Chromium and
     1. generates every ambience loop (audiosynth.js) exactly as the game does,
     2. renders a 40-second "walk" through the real AudioManager + ambience code in an OfflineAudioContext:
        meadow by day -> the lake shore and the waterfall -> a gale -> indoors (mall) -> the shore at night -> back out,
        with footsteps on four surfaces and three water splashes on the way,
   then measures, in Node:
     clipping        any sample above -0.3 dBFS
     DC offset       mean further than 0.01 from zero
     clicks          a jump between neighbouring samples far outside what the sound around it does
                     (second difference more than 12x its local RMS and above an absolute floor)
     pops            a burst shorter than 5 ms standing more than 14 dB above the 5 ms before AND after it
     loop seams      for each loop: the jump across the wrap point (must be an ordinary sample step) and, for the steady
                     noise beds, the level across the crossfade (must be within 1 dB of the rest: that is what an equal-power fade gives)
   It also writes, into tools/reports/audio/: a spectrogram PNG and a WAV for every loop and for the mix, so you can LOOK
   at and LISTEN to exactly what was tested without starting the game.

   What this cannot tell you: whether it sounds pleasant. Tone, balance and "is that bird convincing" need ears.

   Usage (from the project root):   node tools/audiocheck.mjs        (exit code 1 if any check fails)
   ========================================================================== */
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '..', 'public');
const OUT = path.join(HERE, 'reports', 'audio');
fs.mkdirSync(OUT, { recursive: true });

async function loadPlaywright() {
  for (const base of [HERE, process.env.PLAYWRIGHT_PATH || '', '/opt/npm-tools/node_modules/']) {
    if (!base) continue;
    try { const p = createRequire(path.join(base, 'x.js')).resolve('playwright'); const m = await import(pathToFileURL(p).href); return m.chromium ? m : m.default; } catch (_) {}
  }
  console.error('Playwright is not installed. Run:  cd tools && npm install && npx playwright install chromium'); process.exit(2);
}
const MIME = { '.html': 'text/html', '.js': 'text/javascript; charset=utf-8', '.json': 'application/json' };
const srv = http.createServer((req, res) => {
  const p = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  if (p === '/__audiocheck') { res.writeHead(200, { 'Content-Type': 'text/html' }); return res.end('<!doctype html><title>audiocheck</title><script src="vendor/three.min.js"></script>'); }
  const file = path.join(ROOT, path.normalize(p));
  if (!file.startsWith(ROOT)) { res.writeHead(403); return res.end(); }
  fs.readFile(file, (err, data) => { if (err) { res.writeHead(404); return res.end(); } res.writeHead(200, { 'Content-Type': MIME[path.extname(file)] || 'application/octet-stream', 'Cache-Control': 'no-store' }); res.end(data); });
});
await new Promise(r => srv.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${srv.address().port}/`;

/* ---------- analysis ---------- */
const dB = x => 20 * Math.log10(Math.max(x, 1e-9));
function analyse(x, sr, { loop = false, steady = false } = {}) {
  const n = x.length, issues = []; let peak = 0, sum = 0, e = 0;
  for (let i = 0; i < n; i++) { const a = Math.abs(x[i]); if (a > peak) peak = a; sum += x[i]; e += x[i] * x[i]; }
  const rms = Math.sqrt(e / n), dc = sum / n;
  if (peak > 0.966) issues.push(`clipping: peak ${dB(peak).toFixed(2)} dBFS (limit -0.3)`);
  if (Math.abs(dc) > 0.01) issues.push(`DC offset ${dc.toFixed(4)}`);
  /* clicks: second difference against its local RMS (20 ms blocks) */
  const W = Math.max(64, Math.floor(sr * 0.02)); let clicks = 0, worstClick = 0;
  for (let b = 2; b < n; b += W) {
    const end = Math.min(n, b + W); let s2 = 0;
    for (let i = b; i < end; i++) { const d = x[i] - 2 * x[i - 1] + x[i - 2]; s2 += d * d; }
    const loc = Math.sqrt(s2 / (end - b));
    for (let i = b; i < end; i++) { const d = Math.abs(x[i] - 2 * x[i - 1] + x[i - 2]); if (d > 0.06 && d > 12 * loc) { clicks++; if (d > worstClick) worstClick = d; } }
  }
  if (clicks) issues.push(`${clicks} click(s): worst sample jump ${worstClick.toFixed(3)}`);
  /* pops: 2.5 ms frames of the first difference (so slow waves in low rumble are not mistaken for bursts),
     an isolated burst standing over its neighbours 5 ms either side */
  const F = Math.max(16, Math.floor(sr * 0.0025)), fr = []; for (let i = 1; i + F <= n; i += F) { let s = 0; for (let j = 0; j < F; j++) { const d = x[i + j] - x[i + j - 1]; s += d * d; } fr.push(Math.sqrt(s / F)); }
  let pops = 0; for (let i = 2; i < fr.length - 2; i++) if (fr[i] > 0.02 && dB(fr[i]) > dB(fr[i - 2]) + 14 && dB(fr[i]) > dB(fr[i + 2]) + 14) pops++;
  if (pops) issues.push(`${pops} pop(s) shorter than 5 ms`);
  let seam = null;
  if (loop) {
    const m = Math.floor(sr * 0.02); let s2 = 0, c = 0; for (let i = n - m; i < n; i++) { const d = x[i] - x[i - 1]; s2 += d * d; c++; } for (let i = 1; i < m; i++) { const d = x[i] - x[i - 1]; s2 += d * d; c++; }
    const loc = Math.sqrt(s2 / c), jump = Math.abs(x[0] - x[n - 1]);
    seam = { jump: +jump.toFixed(4), localStep: +loc.toFixed(4) };
    if (jump > 0.02 && jump > 3.5 * loc) issues.push(`loop seam: jump ${jump.toFixed(3)} is ${(jump / loc).toFixed(1)}x the local sample step`);
    /* a LINEAR crossfade of two unrelated noises loses ~1.3 dB averaged over the fade (3 dB at its centre); an equal-power one loses nothing */
    if (steady) { const h = Math.floor(sr * steady); let s = 0; for (let i = 0; i < h; i++) s += x[i] * x[i]; const diff = dB(Math.sqrt(s / h)) - dB(rms); seam.levelDb = +diff.toFixed(2); if (Math.abs(diff) > 1.0) issues.push(`loop seam: level is ${diff.toFixed(1)} dB off across the crossfade`); }
  }
  return { peakDb: +dB(peak).toFixed(2), rmsDb: +dB(rms).toFixed(2), dc: +dc.toFixed(5), clicks, pops, seam, issues };
}

/* ---------- spectrogram PNG + WAV ---------- */
function fft(re, im) {
  const n = re.length; for (let i = 1, j = 0; i < n; i++) { let bit = n >> 1; for (; j & bit; bit >>= 1) j ^= bit; j ^= bit; if (i < j) { let t = re[i]; re[i] = re[j]; re[j] = t; t = im[i]; im[i] = im[j]; im[j] = t; } }
  for (let len = 2; len <= n; len <<= 1) { const ang = -2 * Math.PI / len, wr = Math.cos(ang), wi = Math.sin(ang);
    for (let i = 0; i < n; i += len) { let cr = 1, ci = 0; for (let j = 0; j < len / 2; j++) { const ur = re[i + j], ui = im[i + j], vr = re[i + j + len / 2] * cr - im[i + j + len / 2] * ci, vi = re[i + j + len / 2] * ci + im[i + j + len / 2] * cr; re[i + j] = ur + vr; im[i + j] = ui + vi; re[i + j + len / 2] = ur - vr; im[i + j + len / 2] = ui - vi; const t = cr * wr - ci * wi; ci = cr * wi + ci * wr; cr = t; } } }
}
const crcT = (() => { const t = new Uint32Array(256); for (let i = 0; i < 256; i++) { let c = i; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[i] = c >>> 0; } return t; })();
const crc = buf => { let c = 0xffffffff; for (let i = 0; i < buf.length; i++) c = crcT[(c ^ buf[i]) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
function png(w, h, rgb) {
  const raw = Buffer.alloc((w * 3 + 1) * h); for (let y = 0; y < h; y++) { raw[y * (w * 3 + 1)] = 0; rgb.copy(raw, y * (w * 3 + 1) + 1, y * w * 3, (y + 1) * w * 3); }
  const chunk = (type, data) => { const len = Buffer.alloc(4); len.writeUInt32BE(data.length); const td = Buffer.concat([Buffer.from(type), data]), c = Buffer.alloc(4); c.writeUInt32BE(crc(td)); return Buffer.concat([len, td, c]); };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 2;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]);
}
function spectrogram(x, sr, file) {
  const N = 1024, H = 256, cols = Math.min(1400, Math.max(64, Math.floor((x.length - N) / 256))), hop = Math.max(1, Math.floor((x.length - N) / cols)), rgb = Buffer.alloc(cols * H * 3), win = new Float32Array(N);
  for (let i = 0; i < N; i++) win[i] = 0.5 - 0.5 * Math.cos(2 * Math.PI * i / N);
  const re = new Float32Array(N), im = new Float32Array(N);
  for (let c = 0; c < cols; c++) {
    for (let i = 0; i < N; i++) { re[i] = (x[c * hop + i] || 0) * win[i]; im[i] = 0; }
    fft(re, im);
    for (let y = 0; y < H; y++) {
      const b = Math.floor((1 - y / H) * (N / 2 - 1) * Math.min(1, 16000 / (sr / 2))), mag = Math.hypot(re[b], im[b]) / (N / 4), v = Math.min(1, Math.max(0, (dB(mag) + 100) / 80)), o = (y * cols + c) * 3;
      rgb[o] = Math.round(255 * Math.min(1, v * 1.6)); rgb[o + 1] = Math.round(255 * Math.max(0, v * 1.7 - 0.5)); rgb[o + 2] = Math.round(255 * (v < 0.5 ? v * 1.2 : Math.max(0, 1.6 - v * 2) + Math.max(0, v - 0.8) * 4));
    }
  }
  fs.writeFileSync(file, png(cols, H, rgb));
}
function wav(chs, sr, file) {
  const n = chs[0].length, c = chs.length, b = Buffer.alloc(44 + n * c * 2);
  b.write('RIFF', 0); b.writeUInt32LE(36 + n * c * 2, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(c, 22); b.writeUInt32LE(sr, 24); b.writeUInt32LE(sr * c * 2, 28); b.writeUInt16LE(c * 2, 32); b.writeUInt16LE(16, 34); b.write('data', 36); b.writeUInt32LE(n * c * 2, 40);
  for (let i = 0; i < n; i++) for (let k = 0; k < c; k++) b.writeInt16LE(Math.round(Math.max(-1, Math.min(1, chs[k][i])) * 32767), 44 + (i * c + k) * 2);
  fs.writeFileSync(file, b);
}
const f32 = b64 => { const buf = Buffer.from(b64, 'base64'); return new Float32Array(buf.buffer, buf.byteOffset, buf.byteLength / 4); };

/* ---------- self-test: the detectors must catch deliberately broken audio, or a PASS means nothing ---------- */
{
  const sr = 32000, n = sr * 2, rnd = (() => { let a = 7; return () => (a = a * 16807 % 2147483647) / 2147483647 * 2 - 1; })();
  const click = new Float32Array(n); for (let i = 0; i < n; i++) click[i] = 0.3 * Math.sin(i * 0.02) + (i > n / 2 ? 0.25 : 0);               // a step in a smooth tone
  const pop = new Float32Array(n); for (let i = 0; i < n; i++) pop[i] = 0.01 * rnd(); for (let i = 0; i < 64; i++) pop[n / 2 + i] += 0.6 * rnd();   // a 2 ms burst
  const lin = new Float32Array(n), xf = sr / 2, raw = new Float32Array(n + xf); for (let i = 0; i < n + xf; i++) raw[i] = 0.3 * rnd();
  for (let i = 0; i < n; i++) lin[i] = i < xf ? raw[i] * (i / xf) + raw[n + i] * (1 - i / xf) : raw[i];                                      // the old LINEAR seam
  const hot = new Float32Array(n).fill(0).map((_, i) => 0.99 * Math.sin(i * 0.05));
  const ok = analyse(click, sr).clicks > 0 && analyse(pop, sr).pops > 0 && analyse(lin, sr, { loop: true, steady: 0.5 }).issues.some(s => /seam/.test(s)) && analyse(hot, sr).issues.some(s => /clipping/.test(s));
  console.log('detector self-test (a click, a 2 ms pop, a linear loop seam, a clipped tone): ' + (ok ? 'all four caught' : 'FAILED'));
  if (!ok) process.exit(3);
}

/* ---------- run ---------- */
const pw = await loadPlaywright();
const launch = { headless: true, args: ['--mute-audio'] };
let browser; try { browser = await pw.chromium.launch(launch); } catch (_) { browser = await pw.chromium.launch({ ...launch, channel: 'chrome' }); }
const page = await browser.newPage();
const errors = []; page.on('pageerror', e => errors.push(String(e && e.stack || e).slice(0, 500))); page.on('console', m => { if (m.type() === 'error') errors.push(m.text().slice(0, 300)); });
await page.goto(base + '__audiocheck');
await page.evaluate(() => { window.b64 = f => { const u = new Uint8Array(f.buffer, f.byteOffset, f.byteLength); let s = ''; for (let i = 0; i < u.length; i += 0x8000) s += String.fromCharCode.apply(null, u.subarray(i, i + 0x8000)); return btoa(s); }; });

const STEADY = { pink: 0.5, white: 0.2, brown: 0.5, windLow: 0.8, air: 0.5, room: 0.8, fall: 0.5 };   // crossfade length (s) of the steady noise beds
const ids = await page.evaluate(async () => { const m = await import('./audiosynth.js'); window.SY = m; return m.ORDER.map(id => [id, m.LOOPS[id].rate, m.LOOPS[id].seconds]); });
let failed = 0, genMs = 0; const rows = [];
for (const [id, rate, seconds] of ids) {
  const r = await page.evaluate(id => { const L = window.SY.LOOPS[id], t = performance.now(), d = window.SY.generate(L.kind, L.rate, L.seconds, L.seed); return { ms: performance.now() - t, data: window.b64(d) }; }, id);
  const x = f32(r.data), a = analyse(x, rate, { loop: true, steady: STEADY[id] || 0 }); genMs += r.ms;
  spectrogram(x, rate, path.join(OUT, `loop-${id}.png`)); wav([x], rate, path.join(OUT, `loop-${id}.wav`));
  rows.push({ id, seconds, rate, ...a, genMs: Math.round(r.ms) }); if (a.issues.length) failed++;
}

/* the mix: the real AudioManager + ambience, rendered offline */
const mix = await page.evaluate(async () => {
  const SR = 44100, SEC = 40, ctx = new OfflineAudioContext(2, SR * SEC, SR);
  const { createAudio } = await import('./audio.js'), { createAmbience, stepVoice, splashVoice } = await import('./ambience.js');
  const { LC, lakePoint, streamPointAt } = await import('./parkfield.js');
  const audio = createAudio({ context: ctx, sync: true, manifest: null });
  const wind = { strength: 0.8, angle: 0.4, gustAt(x, z, t) { return 0.5 + 0.5 * Math.sin(t * 0.55 - (x * Math.cos(this.angle) + z * Math.sin(this.angle)) * 0.045); } };
  const cam = { position: new THREE.Vector3(60, 2, 40), yaw: 0, getWorldDirection(v) { return v.set(-Math.sin(this.yaw), 0, -Math.cos(this.yaw)); } };
  let inMall = false, elev = 35, rainAmt = 0;
  const trees = { list: [[70, 50], [48, 30], [80, 20], [40, 60], [90, 55], [30, 20], [100, 30], [20, 50]].map(([x, z]) => ({ x, z, hgt: 9, crown: { x, y: 8, z, rx: 4, ry: 4, rz: 4 } })), countNear: (x, z) => Math.max(0, 3 - Math.hypot(x - 60, z - 40) / 30) };
  const amb = createAmbience({ audio, wind, camera: cam, trees, mall: { where: () => inMall ? 'L0' : '' }, getElev: () => elev, getRain: () => rainAmt });
  audio.setQuality({ sources: 11, tier: 1 });
  audio.unlock();
  const falls = streamPointAt(2.2), shore = lakePoint(0.9, 1.12), meadow = { x: 60, z: 40 }, p = { x: 60, y: 3.7, z: 40, speed: 0, wade: 0 };
  const mix = (a, b, k) => ({ x: a.x + (b.x - a.x) * k, z: a.z + (b.z - a.z) * k }), sm = (a, b, x) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
  const dt = 1 / 15; let steps = 0, maxNodes = 0;
  for (let t = 0; t < SEC - 0.2; t += dt) {
    audio.setNow(t);
    let q;
    if (t < 8) q = meadow; else if (t < 13) q = mix(meadow, falls, sm(8, 13, t)); else if (t < 20) q = mix(falls, shore, sm(13, 16, t)); else if (t < 32) q = shore; else q = mix(shore, meadow, sm(32, 38, t));
    p.x = q.x; p.z = q.z; cam.position.set(p.x, 3.7, p.z); cam.yaw = t * 0.35;
    wind.strength = 0.8 + 1.3 * sm(14, 17, t) * (1 - sm(19, 21, t));              // a gale between 14 s and 20 s
    inMall = t >= 21 && t < 26;                                                    // "indoors" for 5 s
    elev = t >= 26 && t < 33 ? -20 : 35;                                           // night at the shore
    rainAmt = t >= 34 ? Math.min(1, (t - 34) / 2) : 0;                           // Phase 3: a downpour for the last 6 s, with two thunderclaps
    for (const [ts, dist, pw] of [[35.5, 450, 1.1], [38.0, 2600, 0.8]]) if (t <= ts && t + dt > ts) amb.thunder(dist, pw);
    amb.tick(dt, t, p);
    const moving = (t > 8 && t < 16) || (t >= 21 && t < 26) || t > 32;
    if (moving && Math.floor(t / 0.5) !== Math.floor((t - dt) / 0.5)) { const surf = inMall ? 'floor' : ['grass', 'tar', 'wood', 'grass'][steps++ % 4]; audio.shot((c, d, b, t0) => stepVoice(c, d, b, t0, surf, 1)); }
    for (const [ts, kind] of [[17.5, 'enter'], [18.4, 'step'], [19.3, 'exit']]) if (t <= ts && t + dt > ts) audio.shot((c, d, b, t0) => splashVoice(c, d, b, t0, kind, 1, 0.4));
    maxNodes = Math.max(maxNodes, audio.state().nodes);
  }
  const out = await ctx.startRendering();
  return { sr: SR, l: window.b64(out.getChannelData(0)), r: window.b64(out.getChannelData(1)), maxNodes, zones: amb.zones(), state: audio.state() };
});
await browser.close(); srv.close();

const L = f32(mix.l), Rr = f32(mix.r), aL = analyse(L, mix.sr), aR = analyse(Rr, mix.sr);
const mono = new Float32Array(L.length); for (let i = 0; i < L.length; i++) mono[i] = (L[i] + Rr[i]) / 2;
spectrogram(mono, mix.sr, path.join(OUT, 'mix-walk.png')); wav([L, Rr], mix.sr, path.join(OUT, 'mix-walk.wav'));
const mixIssues = [...aL.issues.map(s => 'L: ' + s), ...aR.issues.map(s => 'R: ' + s)];
if (mix.maxNodes > 70) mixIssues.push(`persistent audio nodes peaked at ${mix.maxNodes} (budget 70)`);
/* section loudness, to see the zones actually differ */
const sec = (a, b) => { let e = 0; const i0 = Math.floor(a * mix.sr), i1 = Math.floor(b * mix.sr); for (let i = i0; i < i1; i++) e += mono[i] * mono[i]; return +dB(Math.sqrt(e / (i1 - i0))).toFixed(1); };
const sections = { 'meadow, day (2-8 s)': sec(2, 8), 'at the waterfall (12-14 s)': sec(12, 14), 'gale at the shore (16-20 s)': sec(16, 20), 'indoors (23-26 s)': sec(23, 26), 'shore at night (28-32 s)': sec(28, 32), 'rain + thunder (37-39.5 s)': sec(37, 39.5) };

const pad = (s, n) => String(s).padEnd(n), num = (s, n) => String(s).padStart(n);
console.log('\n=== loops (audiosynth.js) ===   total synthesis time on this machine: ' + Math.round(genMs) + ' ms (in the game this runs in a worker)');
console.log(pad('loop', 10) + num('sec', 5) + num('rate', 7) + num('peak dB', 9) + num('rms dB', 8) + num('dc', 9) + num('clicks', 7) + num('pops', 6) + num('seam jump', 11) + num('seam dB', 9) + '  result');
for (const r of rows) console.log(pad(r.id, 10) + num(r.seconds, 5) + num(r.rate, 7) + num(r.peakDb, 9) + num(r.rmsDb, 8) + num(r.dc, 9) + num(r.clicks, 7) + num(r.pops, 6) + num(r.seam.jump, 11) + num(r.seam.levelDb ?? '-', 9) + '  ' + (r.issues.length ? 'FAIL: ' + r.issues.join('; ') : 'ok'));
console.log('\n=== 40 s walk through the real mixer (offline render, stereo) ===');
console.log(`peak L ${aL.peakDb} dBFS, R ${aR.peakDb} dBFS · rms ${aL.rmsDb} / ${aR.rmsDb} dBFS · clicks ${aL.clicks + aR.clicks} · pops ${aL.pops + aR.pops} · persistent nodes peaked at ${mix.maxNodes} of 70`);
Object.entries(sections).forEach(([k, v]) => console.log('   ' + pad(k, 30) + num(v, 7) + ' dBFS'));
if (errors.length) { console.log('PAGE ERRORS:'); errors.forEach(e => console.log('  ✗ ' + e)); }
if (mixIssues.length) mixIssues.forEach(s => console.log('  FAIL: ' + s));
fs.writeFileSync(path.join(OUT, 'audiocheck.json'), JSON.stringify({ when: new Date().toISOString(), loops: rows, mix: { L: aL, R: aR, maxNodes: mix.maxNodes, sections }, errors }, null, 1));
const bad = failed + mixIssues.length + errors.length;
console.log('\n' + (bad ? `RESULT: FAIL (${bad} problem(s))` : 'RESULT: PASS (no clipping, clicks, pops, DC or seam problems)') + '\nListen / look: tools/reports/audio/*.wav and *.png');
process.exit(bad ? 1 : 0);
