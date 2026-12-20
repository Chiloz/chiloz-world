#!/usr/bin/env python3
"""tools/godot/makelines.py — D4 (day shift, docs/ROADMAP.md): records the story lines with Piper TTS, offline and free.

Every line in the story (godot/scripts/game/story.gd: CH1..CH4 ...) is spoken by Piper into
godot/audio/lines/<md5 of the line>.ogg; scripts/sound/voices.gd plays a recording when one exists and babbles when not.
Each speaker gets their own Piper voice (VOICES below). Runs on the laptop (needs internet ONCE to get Piper + voices):

    pip install piper-tts --break-system-packages        # ~20 MB + onnxruntime
    python3 -m piper.download_voices en_GB-southern_english_female-low en_US-ryan-low en_GB-alan-low   # ~20-60 MB each
    python3 tools/godot/makelines.py                        # needs ffmpeg for .ogg

Check the sizes printed by the download before saying yes on a weak connection.
"""
import hashlib, os, re, subprocess, sys, tempfile

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), '..', '..'))
STORY = os.path.join(ROOT, 'godot', 'scripts', 'game', 'story.gd')
OUT = os.path.join(ROOT, 'godot', 'audio', 'lines')
VOICES = {   # speaker -> Piper voice (change freely)
    'Mama Bwalya': 'en_GB-southern_english_female-low',
    'Old Kalaba': 'en_GB-alan-low',
    '': 'en_US-ryan-low',          # the narrator
}

def lines():
    src = open(STORY, encoding='utf-8').read()
    for who, text in re.findall(r'\["([^"]*)", "((?:[^"\\]|\\.)*)"\]', src):
        yield who, text.replace('\\"', '"')

def main():
    os.makedirs(OUT, exist_ok=True)
    n = 0
    for who, text in lines():
        key = hashlib.md5(text.strip().encode('utf-8')).hexdigest()
        dst = os.path.join(OUT, key + '.ogg')
        if os.path.exists(dst):
            continue
        voice = VOICES.get(who, VOICES[''])
        with tempfile.NamedTemporaryFile(suffix='.wav', delete=False) as tmp:
            wav = tmp.name
        r = subprocess.run([sys.executable, '-m', 'piper', '-m', voice, '-f', wav], input=text.encode('utf-8'))
        if r.returncode != 0:
            print('piper failed for:', text[:60]); continue
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', wav, '-c:a', 'libvorbis', '-q:a', '3', dst], check=True)
        os.remove(wav)
        n += 1
        print('recorded', who or 'narrator', '|', text[:60])
    print('done:', n, 'new lines in', OUT)

if __name__ == '__main__':
    main()
