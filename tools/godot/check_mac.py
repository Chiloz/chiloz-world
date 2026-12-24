#!/usr/bin/env python3
"""Checks ChilozWorld-Mac.zip without a Mac: both processors in the program, bundle id, lowest macOS versions, signature, game data, start rights.
   python3 tools/godot/check_mac.py build/app/1.0.0/ChilozWorld-Mac.zip"""
import plistlib, struct, sys, zipfile
z = zipfile.ZipFile(sys.argv[1]); names = z.namelist(); bad = []
def ok(c, t):
    print(('  ok   ' if c else '  FAIL ') + t)
    if not c: bad.append(t)
info = [n for n in names if n.endswith('.app/Contents/Info.plist')]
ok(len(info) == 1, 'one app in the zip: ' + (info[0].split('/')[0] if info else '?'))
if not info: sys.exit(1)
root = info[0][:-len('Info.plist')]; p = plistlib.loads(z.read(info[0]))
ok(p.get('CFBundleIdentifier') == 'com.jokachi.chilozworld', 'bundle id ' + str(p.get('CFBundleIdentifier')))
print('  version', p.get('CFBundleShortVersionString'), '| lowest macOS', p.get('LSMinimumSystemVersion'), p.get('LSMinimumSystemVersionByArchitecture'))
exe = root + 'MacOS/' + p['CFBundleExecutable']; b = z.read(exe)
magic, n = struct.unpack('>II', b[:8]); cpus = {struct.unpack('>I', b[8 + 20 * i:12 + 20 * i])[0] for i in range(n)} if magic == 0xCAFEBABE else set()
ok({0x01000007, 0x0100000C} <= cpus, 'runs on Intel and on Apple Silicon')
def signed(off):
    cmds, = struct.unpack('<I', b[off + 16:off + 20]); q = off + 32
    for _ in range(cmds):
        c, s = struct.unpack('<II', b[q:q + 8])
        if c == 0x1D: return True
        q += s
    return False
ok(bool(cpus) and all(signed(struct.unpack('>I', b[16 + 20 * i:20 + 20 * i])[0]) for i in range(n)), 'both halves carry a signature (Apple Silicon refuses unsigned programs)')
ok(root + '_CodeSignature/CodeResources' in names, 'the bundle is sealed')
ok(any(x.startswith(root + 'Resources/') and x.endswith('.pck') for x in names), 'game data inside')
ok((z.getinfo(exe).external_attr >> 16) & 0o111 != 0, 'the program may be started')
sys.exit(1 if bad else 0)
