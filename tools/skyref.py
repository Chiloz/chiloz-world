#!/usr/bin/env python3
"""Independent reference for tools/skycheck.mjs: asks astropy (ERFA/builtin ephemeris) where the sun, moon, planets and
the 30 brightest catalogue stars are over Lusaka at a set of moments, with no refraction. Writes reports/sky/reference.json.
Needs: pip install astropy   and   public/assets/stars.bin (made by tools/buildsky.py)."""
import json, sys, os
import numpy as np
from astropy.time import Time
from astropy.coordinates import EarthLocation, AltAz, SkyCoord, get_body
import astropy.units as u
from astropy.utils import iers
iers.conf.auto_download = False
iers.conf.iers_degraded_accuracy = 'ignore'

here = os.path.dirname(os.path.abspath(__file__))
raw = np.fromfile(os.path.join(here, '..', 'public', 'assets', 'stars.bin'), dtype=np.dtype([('ra', '<u2'), ('dec', '<u2'), ('mag', 'u1'), ('bv', 'u1')]))
allstars = [(r['ra'] / 65535 * 360, r['dec'] / 65535 * 180 - 90, r['mag'] / 20 - 2, r['bv'] / 95 - 0.5) for r in raw]   # decoded exactly as the game decodes it
bright = sorted(allstars, key=lambda s: s[2])[:30]                 # [ra_deg, dec_deg, mag, bv]
loc = EarthLocation(lat=-15.4167 * u.deg, lon=28.2833 * u.deg, height=1280 * u.m)
# local civil moments (Lusaka, UTC+2): (year, month, day, hour)
moments = [(2026, 11, 20, 3.0), (2026, 11, 20, 12.0), (2026, 11, 20, 21.0), (2027, 3, 15, 20.0), (2026, 7, 1, 5.5), (2026, 10, 8, 18.0), (2028, 1, 9, 23.0), (2030, 6, 21, 19.0)]
out = []
for (y, m, d, h) in moments:
    t = Time(f'{y:04d}-{m:02d}-{d:02d}T00:00:00', scale='utc') + (h - 2.0) * u.hour
    frame = AltAz(obstime=t, location=loc)          # pressure 0: no refraction
    rec = {'y': y, 'm': m, 'd': d, 'h': h, 'bodies': {}, 'stars': []}
    for name in ['sun', 'moon', 'mercury', 'venus', 'mars', 'jupiter', 'saturn']:
        aa = get_body(name, t, loc).transform_to(frame)
        rec['bodies'][name] = [float(aa.alt.deg), float(aa.az.deg)]
    for s in bright:
        aa = SkyCoord(ra=s[0] * u.deg, dec=s[1] * u.deg, frame='icrs').transform_to(frame)
        rec['stars'].append([s[0], s[1], s[2], float(aa.alt.deg), float(aa.az.deg)])
    out.append(rec)
os.makedirs(os.path.join(here, 'reports', 'sky'), exist_ok=True)
json.dump({'note': 'astropy ' + __import__('astropy').__version__ + ', no refraction, Lusaka -15.4167 28.2833', 'moments': out}, open(os.path.join(here, 'reports', 'sky', 'reference.json'), 'w'))
print('wrote reference for', len(out), 'moments')
