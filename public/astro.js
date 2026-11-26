/* ==========================================================================
   astro.js — where the sun, moon, planets and stars really are over Lusaka. Pure maths, no THREE, no DOM,
   so tools/skycheck.mjs can run the very same code in Node and compare it with an independent ephemeris.

   Inputs are a game DATE (whole days since 2000-01-01, see dayNumber) and a CIVIL HOUR in Lusaka (CAT = UTC+2, no daylight saving).
   Everything else follows: Julian date -> sidereal time -> positions.

   Accuracy (checked in tools/skycheck.mjs against astropy, see tools/reports/sky/):
     sun       about 0.02 deg       (Almanac low-precision series)
     moon      about 0.2 deg        (Montenbruck & Pfleger low-precision series, with topocentric parallax)
     planets   about 0.1 - 0.3 deg  (Schlyter's orbital elements + the big Jupiter / Saturn perturbations)
     stars     about 0.02 deg       (J2000 catalogue positions + IAU-1976 precession; no nutation, aberration or refraction)
   That is far below what the eye can tell on a phone screen (one pixel is ~0.05 deg).

   World frame used by the game: +X east, +Y up, -Z north.
   ========================================================================== */

export const DEG = Math.PI / 180, TAU = Math.PI * 2;
export const LAT_DEG = -15.4167, LON_DEG = 28.2833, TZ_HOURS = 2;     // Lusaka
export const LAT = LAT_DEG * DEG, LON = LON_DEG * DEG;
const JD_2000_0 = 2451544.5;                                           // JD of 2000-01-01 00:00 UT

const frac = x => x - Math.floor(x);
const wrap2pi = x => { x %= TAU; return x < 0 ? x + TAU : x; };

/* ---------- calendar ---------- */
/* whole days since 2000-01-01 for a calendar date (month is 1-12) */
export function dayNumber(y, m, d) { return Math.round((Date.UTC(y, m - 1, d) - Date.UTC(2000, 0, 1)) / 86400000); }
export function dateOf(day) { const D = new Date(Date.UTC(2000, 0, 1 + day)); return { y: D.getUTCFullYear(), m: D.getUTCMonth() + 1, d: D.getUTCDate(), dow: D.getUTCDay(), doy: Math.round((Date.UTC(D.getUTCFullYear(), D.getUTCMonth(), D.getUTCDate()) - Date.UTC(D.getUTCFullYear(), 0, 1)) / 86400000) }; }
/* today's date in Lusaka (UTC+2), from any clock reading in ms since 1970 */
export function todayInLusaka(ms = Date.now()) { const D = new Date(ms + TZ_HOURS * 3600000); return { day: dayNumber(D.getUTCFullYear(), D.getUTCMonth() + 1, D.getUTCDate()), hour: D.getUTCHours() + D.getUTCMinutes() / 60 + D.getUTCSeconds() / 3600 }; }
export const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
export const WEEKDAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
/* Julian date (UT) of a civil moment in Lusaka */
export function julian(day, hour) { return JD_2000_0 + day + (hour - TZ_HOURS) / 24; }

/* ---------- small vector helpers (plain arrays) ---------- */
const eqVec = (ra, dec) => [Math.cos(dec) * Math.cos(ra), Math.cos(dec) * Math.sin(ra), Math.sin(dec)];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const mul3 = (A, B) => { const o = new Array(9); for (let r = 0; r < 3; r++) for (let c = 0; c < 3; c++) o[r * 3 + c] = A[r * 3] * B[c] + A[r * 3 + 1] * B[3 + c] + A[r * 3 + 2] * B[6 + c]; return o; };
const Rz = a => { const c = Math.cos(a), s = Math.sin(a); return [c, s, 0, -s, c, 0, 0, 0, 1]; };        // passive rotations (they turn the axes, not the vector)
const Ry = a => { const c = Math.cos(a), s = Math.sin(a); return [c, 0, -s, 0, 1, 0, s, 0, c]; };

/* ---------- time ---------- */
export function gmst(jd) {                                             // Greenwich mean sidereal time, radians
  const d = jd - 2451545.0, T = d / 36525;
  return wrap2pi((280.46061837 + 360.98564736629 * d + 0.000387933 * T * T - T * T * T / 38710000) * DEG);
}
/* J2000 equatorial -> equatorial of date (IAU 1976 precession). Returns a row-major 3x3. */
export function precessionMatrix(jd) {
  const T = (jd - 2451545.0) / 36525, as = DEG / 3600;
  const zeta = (2306.2181 * T + 0.30188 * T * T + 0.017998 * T * T * T) * as;
  const z = (2306.2181 * T + 1.09468 * T * T + 0.018203 * T * T * T) * as;
  const th = (2004.3109 * T - 0.42665 * T * T - 0.041833 * T * T * T) * as;
  return mul3(Rz(-z), mul3(Ry(th), Rz(-zeta)));        // passive form: Rz(-z) Ry(theta) Rz(-zeta)
}
/* equatorial of date -> world axes. Rows are the observer's east, up and -north in equatorial coordinates. */
export function horizonMatrix(lst) {
  const sl = Math.sin(LAT), cl = Math.cos(LAT), st = Math.sin(lst), ct = Math.cos(lst);
  return [-st, ct, 0,                       // east
          cl * ct, cl * st, sl,             // up
          sl * ct, sl * st, -cl];           // -north
}
const apply = (M, v) => [M[0] * v[0] + M[1] * v[1] + M[2] * v[2], M[3] * v[0] + M[4] * v[1] + M[5] * v[2], M[6] * v[0] + M[7] * v[1] + M[8] * v[2]];
/* world unit vector -> altitude and azimuth (azimuth from north through east), degrees */
export function altAz(w) { const alt = Math.asin(Math.max(-1, Math.min(1, w[1]))) / DEG; let az = Math.atan2(w[0], -w[2]) / DEG; if (az < 0) az += 360; return { alt, az }; }

/* ---------- sun ---------- */
function sunEcl(jd) {
  const n = jd - 2451545.0, L = 280.460 + 0.9856474 * n, g = (357.528 + 0.9856003 * n) * DEG;
  const lam = (L + 1.915 * Math.sin(g) + 0.020 * Math.sin(2 * g)) * DEG, r = 1.00014 - 0.01671 * Math.cos(g) - 0.00014 * Math.cos(2 * g);
  return { lam, r, eps: (23.439 - 0.0000004 * n) * DEG };
}
const eclToEq = (lam, bet, eps) => {
  const x = Math.cos(bet) * Math.cos(lam), y = Math.cos(bet) * Math.sin(lam) * Math.cos(eps) - Math.sin(bet) * Math.sin(eps), z = Math.cos(bet) * Math.sin(lam) * Math.sin(eps) + Math.sin(bet) * Math.cos(eps);
  return [x, y, z];
};

/* ---------- moon (Montenbruck & Pfleger, low precision) ---------- */
function moonEcl(jd) {
  const T = (jd - 2451545.0) / 36525;
  const l0 = frac(0.606433 + 1336.855225 * T), l = TAU * frac(0.374897 + 1325.552410 * T), ls = TAU * frac(0.993133 + 99.997361 * T);
  const d = TAU * frac(0.827361 + 1236.853086 * T), f = TAU * frac(0.259086 + 1342.227825 * T);
  const dl = 22640 * Math.sin(l) - 4586 * Math.sin(l - 2 * d) + 2370 * Math.sin(2 * d) + 769 * Math.sin(2 * l) - 668 * Math.sin(ls) - 412 * Math.sin(2 * f)
    - 212 * Math.sin(2 * l - 2 * d) - 206 * Math.sin(l + ls - 2 * d) + 192 * Math.sin(l + 2 * d) - 165 * Math.sin(ls - 2 * d) - 125 * Math.sin(d)
    - 110 * Math.sin(l + ls) + 148 * Math.sin(l - ls) - 55 * Math.sin(2 * f - 2 * d);
  const s = f + (dl + 412 * Math.sin(2 * f) + 541 * Math.sin(ls)) / 206264.8, h = f - 2 * d;
  const nn = -526 * Math.sin(h) + 44 * Math.sin(l + h) - 31 * Math.sin(-l + h) - 23 * Math.sin(ls + h) + 11 * Math.sin(-ls + h) - 25 * Math.sin(-2 * l + f) + 21 * Math.sin(-l + f);
  const lam = TAU * frac(l0 + dl / 1296e3), bet = (18520.0 * Math.sin(s) + nn) / 206264.8;
  /* distance in km: the largest terms of the Meeus series */
  const dist = 385000.56 - 20905.355 * Math.cos(l) - 3699.111 * Math.cos(2 * d - l) - 2955.968 * Math.cos(2 * d) - 569.925 * Math.cos(2 * l) + 48.888 * Math.cos(ls) - 3.149 * Math.cos(2 * f)
    + 246.158 * Math.cos(2 * d - 2 * l) - 152.138 * Math.cos(2 * d - l - ls) - 170.733 * Math.cos(2 * d + l) - 204.586 * Math.cos(2 * d - ls) - 129.620 * Math.cos(l - ls) + 108.743 * Math.cos(d) + 104.755 * Math.cos(l + ls);
  return { lam, bet, dist };
}

/* ---------- planets (P. Schlyter's elements, epoch 1999-12-31.0; angles in degrees) ---------- */
const PLANETS = {
  Mercury: { N: [48.3313, 3.24587e-5], i: [7.0047, 5.00e-8], w: [29.1241, 1.01444e-5], a: 0.387098, e: [0.205635, 5.59e-10], M: [168.6562, 4.0923344368], mag: [-0.36, 0.027, 2.2e-13, 6] },
  Venus:   { N: [76.6799, 2.46590e-5], i: [3.3946, 2.75e-8], w: [54.8910, 1.38374e-5], a: 0.723330, e: [0.006773, -1.302e-9], M: [48.0052, 1.6021302244], mag: [-4.34, 0.013, 4.2e-7, 3] },
  Mars:    { N: [49.5574, 2.11081e-5], i: [1.8497, -1.78e-8], w: [286.5016, 2.92961e-5], a: 1.523688, e: [0.093405, 2.516e-9], M: [18.6021, 0.5240207766], mag: [-1.51, 0.016, 0, 1] },
  Jupiter: { N: [100.4542, 2.76854e-5], i: [1.3030, -1.557e-7], w: [273.8777, 1.64505e-5], a: 5.20256, e: [0.048498, 4.469e-9], M: [19.8950, 0.0830853001], mag: [-9.25, 0.014, 0, 1] },
  Saturn:  { N: [113.6634, 2.38980e-5], i: [2.4886, -1.081e-7], w: [339.3939, 2.97661e-5], a: 9.55475, e: [0.055546, -9.499e-9], M: [316.9670, 0.0334442282], mag: [-8.9, 0.044, 0, 1] }
};
function planetHelio(P, d, allMs) {                                    // heliocentric ecliptic x, y, z (AU) with the Jupiter/Saturn perturbations
  const N = (P.N[0] + P.N[1] * d) * DEG, inc = (P.i[0] + P.i[1] * d) * DEG, w = (P.w[0] + P.w[1] * d) * DEG, e = P.e[0] + P.e[1] * d, M = (P.M[0] + P.M[1] * d) * DEG;
  let E = M + e * Math.sin(M) * (1 + e * Math.cos(M));
  for (let k = 0; k < 6; k++) E -= (E - e * Math.sin(E) - M) / (1 - e * Math.cos(E));
  const xv = P.a * (Math.cos(E) - e), yv = P.a * Math.sqrt(1 - e * e) * Math.sin(E), v = Math.atan2(yv, xv), r = Math.hypot(xv, yv);
  const vw = v + w, x = r * (Math.cos(N) * Math.cos(vw) - Math.sin(N) * Math.sin(vw) * Math.cos(inc)), y = r * (Math.sin(N) * Math.cos(vw) + Math.cos(N) * Math.sin(vw) * Math.cos(inc)), z = r * Math.sin(vw) * Math.sin(inc);
  let lon = Math.atan2(y, x), lat = Math.atan2(z, Math.hypot(x, y)), rr = Math.hypot(x, y, z);
  if (allMs && P.a > 5) {
    const Mj = allMs.Jupiter, Ms = allMs.Saturn;
    if (P.a < 6) lon += (-0.332 * Math.sin(2 * Mj - 5 * Ms - 67.6 * DEG) - 0.056 * Math.sin(2 * Mj - 2 * Ms + 21 * DEG) + 0.042 * Math.sin(3 * Mj - 5 * Ms + 21 * DEG) - 0.036 * Math.sin(Mj - 2 * Ms) + 0.022 * Math.cos(Mj - Ms) + 0.023 * Math.sin(2 * Mj - 3 * Ms + 52 * DEG) - 0.016 * Math.sin(Mj - 5 * Ms - 69 * DEG)) * DEG;
    else {
      lon += (0.812 * Math.sin(2 * Mj - 5 * Ms - 67.6 * DEG) - 0.229 * Math.cos(2 * Mj - 4 * Ms - 2 * DEG) + 0.119 * Math.sin(Mj - 2 * Ms - 3 * DEG) + 0.046 * Math.sin(2 * Mj - 6 * Ms - 69 * DEG) + 0.014 * Math.sin(Mj - 3 * Ms + 32 * DEG)) * DEG;
      lat += (-0.020 * Math.cos(2 * Mj - 4 * Ms - 2 * DEG) + 0.018 * Math.sin(2 * Mj - 6 * Ms - 49 * DEG)) * DEG;
    }
  }
  return [rr * Math.cos(lat) * Math.cos(lon), rr * Math.cos(lat) * Math.sin(lon), rr * Math.sin(lat), rr];
}

/* ---------- the whole sky for one moment ---------- */
/* Returns the sun, moon and planets as { alt, az (deg), w: world unit vector, ... }, the moon's phase, and `cel`, the 3x3 (row-major)
   that turns a J2000 equatorial unit vector (the star catalogue) into a world vector. */
export function skyAt(day, hour) {
  const jd = julian(day, hour), dS = jd - 2451543.5,   // Schlyter's day count starts at 1999-12-31.0
    lst = wrap2pi(gmst(jd) + LON);
  const H = horizonMatrix(lst);
  const out = { jd, lst, day, hour };

  const se = sunEcl(jd), sunEq = eclToEq(se.lam, 0, se.eps);
  out.sun = bodyOf(H, sunEq); out.sun.dist = se.r;
  out.sun.ra = Math.atan2(sunEq[1], sunEq[0]); out.sun.dec = Math.asin(sunEq[2]);

  /* moon: geocentric, then topocentric (parallax is up to ~1 deg and matters for where it sits against the stars) */
  const me = moonEcl(jd), moonEq = eclToEq(me.lam, me.bet, se.eps), Re = 6378.14, rE = me.dist / Re;
  const up = [H[3], H[4], H[5]], topo = [moonEq[0] * rE - up[0], moonEq[1] * rE - up[1], moonEq[2] * rE - up[2]], tl = Math.hypot(topo[0], topo[1], topo[2]);
  out.moon = bodyOf(H, [topo[0] / tl, topo[1] / tl, topo[2] / tl]); out.moon.distKm = me.dist;
  const elong = Math.acos(Math.max(-1, Math.min(1, dot(moonEq, sunEq))));      // geocentric elongation from the sun
  out.moon.elong = elong / DEG;
  out.moon.illum = (1 - Math.cos(elong)) / 2;                                   // lit fraction of the disc
  /* waxing when the moon is east of the sun along the ecliptic */
  out.moon.waxing = wrap2pi(me.lam - se.lam) < Math.PI;
  out.moon.age = wrap2pi(me.lam - se.lam) / TAU * 29.530588;                    // days since new moon (approximate: by elongation)

  /* planets */
  const Ms = {}; for (const k of ['Jupiter', 'Saturn']) Ms[k] = (PLANETS[k].M[0] + PLANETS[k].M[1] * dS) * DEG;
  const sx = se.r * Math.cos(se.lam), sy = se.r * Math.sin(se.lam);               // the sun, seen from the earth (ecliptic of date)
  out.planets = Object.keys(PLANETS).map(name => {
    const h = planetHelio(PLANETS[name], dS, Ms), gx = h[0] + sx, gy = h[1] + sy, gz = h[2], R = Math.hypot(gx, gy, gz);
    const eq = eclToEq(Math.atan2(gy, gx), Math.asin(gz / R), se.eps), b = bodyOf(H, eq);
    const rr = h[3], FV = Math.acos(Math.max(-1, Math.min(1, (rr * rr + R * R - se.r * se.r) / (2 * rr * R)))) / DEG, mg = PLANETS[name].mag;
    b.name = name; b.mag = mg[0] + 5 * Math.log10(rr * R) + mg[1] * FV + mg[2] * Math.pow(FV, mg[3]); b.dist = R;
    return b;
  });

  /* stars: J2000 -> of date -> world */
  out.cel = mul3(H, precessionMatrix(jd));
  return out;
}
function bodyOf(H, eq) { const w = apply(H, eq), aa = altAz(w); return { w, alt: aa.alt, az: aa.az }; }

/* alt / az of a J2000 catalogue star (right ascension and declination in degrees), for tests and for the "what is that star" console helper */
export function starAltAz(raDeg, decDeg, sky) { const w = apply(sky.cel, eqVec(raDeg * DEG, decDeg * DEG)); return Object.assign(altAz(w), { w }); }

/* ---------- the seasons of Zambia ---------- */
/* How green the land is, 0 (end of the long dry season) .. 1 (mid rains). Month-by-month from the usual rainfall pattern of the Lusaka plateau:
   rains Nov-Apr (peak Dec-Mar), cool dry May-Aug, hot dry Sep-Oct. Linear between the middle of each month. */
const GREEN = [0.85, 0.95, 1.00, 0.85, 0.62, 0.45, 0.35, 0.25, 0.12, 0.16, 0.32, 0.65];       // Jan .. Dec
export function greenness(day) {
  const D = dateOf(day), dim = new Date(Date.UTC(D.y, D.m, 0)).getUTCDate(), x = D.m - 1 + (D.d - 15) / dim;     // month index with the 15th at the middle
  const i = Math.floor(x), f = x - i, a = GREEN[((i % 12) + 12) % 12], b = GREEN[(((i + 1) % 12) + 12) % 12];
  return a + (b - a) * f;
}
export function seasonName(day) {
  const m = dateOf(day).m;
  return m >= 11 || m <= 4 ? 'Rainy season' : m <= 8 ? 'Cool dry season' : 'Hot dry season';
}
/* chance that a given afternoon builds a storm, and how cloudy a typical day is, by month (Lusaka climate: ~850 mm a year, almost all Nov-Apr) */
const RAINY = [0.70, 0.70, 0.60, 0.25, 0.03, 0.0, 0.0, 0.0, 0.01, 0.06, 0.30, 0.60];
const CLOUDY = [0.65, 0.65, 0.55, 0.40, 0.22, 0.15, 0.12, 0.12, 0.15, 0.22, 0.40, 0.58];
export function climate(day) {
  const D = dateOf(day), dim = new Date(Date.UTC(D.y, D.m, 0)).getUTCDate(), x = D.m - 1 + (D.d - 15) / dim, i = Math.floor(x), f = x - i;
  const lerp = T => T[((i % 12) + 12) % 12] + (T[(((i + 1) % 12) + 12) % 12] - T[((i % 12) + 12) % 12]) * f;
  return { rainChance: lerp(RAINY), cloudiness: lerp(CLOUDY), green: greenness(day), season: seasonName(day), haze: Math.max(0, Math.min(1, (0.30 - greenness(day)) / 0.2)) * (D.m >= 8 && D.m <= 10 ? 1 : 0.4) };
}

/* moon phase as a word */
export function phaseWord(moon) {
  const k = moon.illum, w = moon.waxing;
  if (k < 0.03) return 'New moon';
  if (k > 0.97) return 'Full moon';
  if (Math.abs(k - 0.5) < 0.06) return w ? 'First quarter' : 'Last quarter';
  return (k < 0.5 ? (w ? 'Waxing crescent' : 'Waning crescent') : (w ? 'Waxing gibbous' : 'Waning gibbous'));
}
