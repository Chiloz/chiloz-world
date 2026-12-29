#!/usr/bin/env bash
# Chiloz World app releases (phase G7). Builds the Godot app for Linux, Windows and Android, makes the files people
# download, writes version.json (the update feed the app reads) and, with --publish, puts it all on GitHub Releases in
# the PUBLIC repo Chiloz/chiloz-world-releases (free hosting, no Firebase bandwidth used).
#
#   tools/godot/release.sh 0.9.0 --notes "Swimming, sound, street lights"            full build -> build/app/0.9.0/
#   tools/godot/release.sh 0.9.1 --patch --notes "Fixed the dog on the roof"         small patch on top of the last full build
#   ... add --linux-only to a patch: only Linux apps get it (Josaphat tests on his laptop first). Windows, Mac and Android keep what they have;
#       until the next patch for everybody a NEW install there has no patch. That next patch needs a higher number.
#   ... add --publish to upload it (needs `gh` signed in to the Chiloz account)
#   tools/godot/release.sh --setup-android                                           one-time: Android signing tools
#
# FULL release  = new ChilozWorld-Linux.zip, ChilozWorld-Windows.zip, ChilozWorld-Mac.zip (all Macs), ChilozWorld-Android.apk. People download and install
#                 it once (the app shows "Chiloz World X is out - Download" to everyone on an older build).
# PATCH release = only the files that changed since the last full build, as a .pck (usually a few MB). Every app on that
#                 full build downloads it by itself and uses it after a restart. Patches CANNOT change project settings,
#                 autoload lists, the app icon or Boot (scripts/update/boot.gd): those need a full release.
#
# Android signing: GODOT_ANDROID_KEYSTORE_RELEASE_PATH / _USER / _PASSWORD (env), or ~/.chiloz/android.env which sets them.
# KEEP THE KEYSTORE FOREVER: phones only accept an update signed with the same key as the installed app.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GODOT_DIR="$ROOT/godot"
OUT="$ROOT/build/app"
REPO="Chiloz/chiloz-world-releases"
DL="https://github.com/$REPO/releases/download"
FEED="https://raw.githubusercontent.com/$REPO/main/version.json"
PAGE="https://chiloz-world.web.app/download"
GODOT="${GODOT:-godot}"

VERSION=""; PATCH=0; PUBLISH=0; LINUX=0; NOTES=""; SETUP=0
while [ $# -gt 0 ]; do
  case "$1" in
    --patch) PATCH=1 ;;
    --publish) PUBLISH=1 ;;
    --linux-only) LINUX=1 ;;
    --notes) NOTES="$2"; shift ;;
    --setup-android) SETUP=1 ;;
    -h|--help) sed -n 2,24p "$0"; exit 0 ;;
    *) VERSION="$1" ;;
  esac
  shift
done

# ---------------------------------------------------------------- one-time Android tools (no 1 GB Android SDK needed)
# Godot only needs apksigner + zipalign (+ a few folders it checks for) to sign an APK when it does not build with Gradle.
if [ "$SETUP" = 1 ]; then
  SDK="$HOME/.chiloz/android-sdk"
  command -v apksigner >/dev/null && command -v zipalign >/dev/null || sudo apt-get install -y apksigner zipalign
  mkdir -p "$SDK/build-tools/36.1.0" "$SDK/platform-tools" "$SDK/platforms/android-36" "$SDK/cmdline-tools/latest/bin"
  ln -sf "$(command -v apksigner)" "$SDK/build-tools/36.1.0/apksigner"
  ln -sf "$(command -v zipalign)" "$SDK/build-tools/36.1.0/zipalign"
  printf '#!/bin/sh\necho "Android Debug Bridge version 1.0.41"\n' > "$SDK/platform-tools/adb"
  printf '#!/bin/sh\necho 12.0\n' > "$SDK/cmdline-tools/latest/bin/sdkmanager"
  chmod +x "$SDK/platform-tools/adb" "$SDK/cmdline-tools/latest/bin/sdkmanager"
  touch "$SDK/platforms/android-36/android.jar"
  JAVA_HOME_GUESS="$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")"
  echo "Now set these in Godot: Editor > Editor Settings > Export > Android:"
  echo "  Android SDK Path: $SDK"
  echo "  Java SDK Path:    $JAVA_HOME_GUESS"
  echo "(or run: $0 again; the script passes them itself)"
  exit 0
fi

[ -n "$VERSION" ] || { echo "usage: $0 <version> [--patch] [--notes \"...\"] [--publish]"; exit 1; }
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "version must look like 0.9.0"; exit 1; }
[ "$LINUX" = 0 ] || [ "$PATCH" = 1 ] || { echo "--linux-only is for patches"; exit 1; }
[ -f "$HOME/.chiloz/android.env" ] && . "$HOME/.chiloz/android.env"
SDK="${CHILOZ_ANDROID_SDK:-$HOME/.chiloz/android-sdk}"   # the small signing-only kit from --setup-android

DEST="$OUT/$VERSION"
mkdir -p "$DEST"
cd "$GODOT_DIR"
BASE_VERSION="$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)"

# make sure Godot knows where the Android tools are (headless exports read the editor settings)
for CFG in "$HOME/.config/godot/editor_settings-4.8.tres" "$HOME/.config/godot/editor_settings-4.tres"; do
  if [ -d "$SDK" ] && [ -f "$CFG" ] && ! grep -q android_sdk_path "$CFG"; then
    JH="$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")"
    printf 'export/android/android_sdk_path = "%s"\nexport/android/java_sdk_path = "%s"\n' "$SDK" "$JH" >> "$CFG"
  fi
done
if [ ! -f "$HOME/.config/godot/editor_settings-4.8.tres" ] && [ -d "$SDK" ]; then
  mkdir -p "$HOME/.config/godot"
  JH="$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")"
  printf '[gd_resource type="EditorSettings" format=3]\n\n[resource]\nexport/android/android_sdk_path = "%s"\nexport/android/java_sdk_path = "%s"\n' "$SDK" "$JH" > "$HOME/.config/godot/editor_settings-4.8.tres"
fi

sha() { sha256sum "$1" | cut -d' ' -f1; }
size() { stat -c%s "$1"; }

# the baked world must be imported with the newest plan, or players get the old map (2026-12-22)
"$ROOT/tools/godot/freshworld.sh" --check || exit 1
echo "== importing"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true

if [ "$PATCH" = 0 ]; then
  # ------------------------------------------------------------ FULL release
  CODE=$(echo "$VERSION" | awk -F. '{print $1*10000 + $2*100 + $3}')
  sed -i "s/^config\/version=\".*\"/config\/version=\"$VERSION\"/" project.godot
  sed -i "s/^version\/name=\".*\"/version\/name=\"$VERSION\"/; s/^version\/code=.*/version\/code=$CODE/" export_presets.cfg
  echo "== Linux"
  mkdir -p "$DEST/linux" "$DEST/windows"
  "$GODOT" --headless --path . --export-release "Linux" "$DEST/linux/ChilozWorld.x86_64" 2>&1 | grep -E "ERROR|DONE \]" | tail -2
  echo "== Windows"
  "$GODOT" --headless --path . --export-release "Windows" "$DEST/windows/ChilozWorld.exe" 2>&1 | grep -E "ERROR|DONE \]" | tail -2
  echo "== Android"
  if [ -n "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-}" ]; then
    "$GODOT" --headless --path . --export-release "Android" "$DEST/ChilozWorld-Android.apk" 2>&1 | grep -E "ERROR|DONE \]" | tail -2
    "$GODOT" --headless --path . --export-pack "Android" "$DEST/base-android.pck" >/dev/null 2>&1
  else
    echo "   skipped: no Android keystore (GODOT_ANDROID_KEYSTORE_RELEASE_PATH)"
  fi
  # macOS: one app for Apple Silicon and Intel, signed ad-hoc by Godot itself (no Apple account: people press "Open Anyway" once).
  # Its data holds the textures for both kinds of Mac, so it is not the Linux/Windows data: it has its own base for the patches.
  echo "== macOS"
  "$GODOT" --headless --path . --export-release "macOS" "$DEST/ChilozWorld-Mac.zip" 2>&1 | grep -E "ERROR|DONE \]" | tail -2
  [ -s "$DEST/ChilozWorld-Mac.zip" ] || { echo "no macOS build"; exit 1; }
  "$GODOT" --headless --path . --export-pack "macOS" "$DEST/base-macos.pck" >/dev/null 2>&1
  python3 "$ROOT/tools/godot/check_mac.py" "$DEST/ChilozWorld-Mac.zip"
  cp "$DEST/linux/ChilozWorld.pck" "$DEST/base-desktop.pck"
  # the world's textures are stored the same way on every platform, so usually the Android data is byte-identical:
  # then one base (and later one patch) serves all three and nothing is uploaded twice
  if [ -f "$DEST/base-android.pck" ] && cmp -s "$DEST/base-android.pck" "$DEST/base-desktop.pck"; then
    rm "$DEST/base-android.pck"
    echo "   Android data = desktop data (one shared base)"
  fi
  cat > "$DEST/linux/README.txt" <<EOF
Chiloz World $VERSION for Linux
1. Unzip this folder anywhere (keep ChilozWorld.x86_64 and ChilozWorld.pck together).
2. Double-click ChilozWorld.x86_64, or in a terminal: chmod +x ChilozWorld.x86_64 && ./ChilozWorld.x86_64
Updates: small updates download by themselves; for big ones the game shows a Download button.
EOF
  cat > "$DEST/windows/README.txt" <<EOF
Chiloz World $VERSION for Windows
1. Unzip this folder anywhere (keep ChilozWorld.exe and ChilozWorld.pck together).
2. Double-click ChilozWorld.exe. If Windows says "Windows protected your PC": More info > Run anyway
   (the game is not yet signed with a paid certificate).
Updates: small updates download by themselves; for big ones the game shows a Download button.
EOF
  (cd "$DEST/linux" && rm -f ../ChilozWorld-Linux.zip && zip -q -r ../ChilozWorld-Linux.zip .)
  # Linux .deb: double-click it on Mint/Ubuntu/Debian -> installs to /opt/chiloz-world, adds Chiloz World with its icon to
  # the applications menu, and a `chiloz-world` command. (The zip stays for other Linux systems.)
  echo "== Linux .deb"
  PKG="$DEST/deb/chiloz-world"
  rm -rf "$DEST/deb"
  mkdir -p "$PKG/DEBIAN" "$PKG/opt/chiloz-world" "$PKG/usr/share/applications" "$PKG/usr/bin"
  cp "$DEST/linux/ChilozWorld.x86_64" "$DEST/linux/ChilozWorld.pck" "$PKG/opt/chiloz-world/"
  chmod 755 "$PKG/opt/chiloz-world/ChilozWorld.x86_64"
  # a small launcher, not a symlink: Godot looks for ChilozWorld.pck next to the name it was started by
  printf '#!/bin/sh\nexec /opt/chiloz-world/ChilozWorld.x86_64 "$@"\n' > "$PKG/usr/bin/chiloz-world"
  chmod 755 "$PKG/usr/bin/chiloz-world"
  for sz in 16 24 32 48 64 128 256 512; do
    mkdir -p "$PKG/usr/share/icons/hicolor/${sz}x${sz}/apps"
    cp "$ROOT/tools/brand/linux-icons/$sz.png" "$PKG/usr/share/icons/hicolor/${sz}x${sz}/apps/chiloz-world.png"
  done
  cat > "$PKG/usr/share/applications/chiloz-world.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Chiloz World
GenericName=Game
Comment=KOPALA City, Samfya Beach and everything in between
Exec=/opt/chiloz-world/ChilozWorld.x86_64
Path=/opt/chiloz-world
Icon=chiloz-world
Terminal=false
Categories=Game;AdventureGame;
Keywords=chiloz;kopala;jokachi;game;
StartupWMClass=Chiloz World
EOF
  cat > "$PKG/DEBIAN/control" <<EOF
Package: chiloz-world
Version: $VERSION
Section: games
Priority: optional
Architecture: amd64
Depends: libc6 (>= 2.31), libgl1, libx11-6, libxcursor1, libxinerama1, libxrandr2, libxi6
Recommends: libpulse0 | libasound2
Installed-Size: $(du -sk "$PKG/opt" | cut -f1)
Maintainer: Josaphat Chilokoto <josaphatkychiloz@gmail.com>
Homepage: https://chiloz-world.web.app/download
Description: Chiloz World, the game
 KOPALA City, Samfya Beach, the mountain and everything in between. Explore, swim,
 meet people online, earn kwacha and follow the stories. Small updates install
 themselves inside the game.
EOF
  printf '#!/bin/sh\nset -e\ncommand -v update-desktop-database >/dev/null && update-desktop-database -q /usr/share/applications || true\ncommand -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true\nexit 0\n' > "$PKG/DEBIAN/postinst"
  cp "$PKG/DEBIAN/postinst" "$PKG/DEBIAN/postrm"
  chmod 755 "$PKG/DEBIAN/postinst" "$PKG/DEBIAN/postrm"
  dpkg-deb --root-owner-group -Zgzip --build "$PKG" "$DEST/ChilozWorld-Linux.deb" >/dev/null
  (cd "$DEST/windows" && rm -f ../ChilozWorld-Windows.zip && zip -q -r ../ChilozWorld-Windows.zip .)
  ASSETS=("$DEST/ChilozWorld-Linux.deb" "$DEST/ChilozWorld-Linux.zip" "$DEST/ChilozWorld-Windows.zip" "$DEST/base-desktop.pck")
  [ -f "$DEST/ChilozWorld-Android.apk" ] && ASSETS+=("$DEST/ChilozWorld-Android.apk")
  [ -f "$DEST/base-android.pck" ] && ASSETS+=("$DEST/base-android.pck")
  ASSETS+=("$DEST/ChilozWorld-Mac.zip" "$DEST/base-macos.pck")
else
  # ------------------------------------------------------------ PATCH release (on top of BASE_VERSION)
  BASED="$OUT/$BASE_VERSION"
  mkdir -p "$BASED"
  if [ ! -f "$BASED/base-desktop.pck" ]; then
    echo "== fetching base-desktop.pck of $BASE_VERSION"
    curl -fsSL -o "$BASED/base-desktop.pck" "$DL/app-v$BASE_VERSION/base-desktop.pck" || { echo "missing $BASED/base-desktop.pck"; exit 1; }
  fi
  [ -f "$BASED/base-android.pck" ] || curl -fsSL -o "$BASED/base-android.pck" "$DL/app-v$BASE_VERSION/base-android.pck" 2>/dev/null || rm -f "$BASED/base-android.pck"
  [ -n "$(git -C "$ROOT" status --porcelain godot/project.godot)" ] && echo "note: project.godot has changes; a patch cannot carry project settings"
  echo "== desktop patch ($BASE_VERSION -> $VERSION)"
  "$GODOT" --headless --path . --export-patch "Linux" "$DEST/patch-desktop.pck" --patches "$BASED/base-desktop.pck" 2>&1 | grep -E "ERROR" | tail -2 || true
  ASSETS=("$DEST/patch-desktop.pck")
  if [ "$LINUX" = 0 ] && [ -f "$BASED/base-android.pck" ]; then
    echo "== android patch"
    "$GODOT" --headless --path . --export-patch "Android" "$DEST/patch-android.pck" --patches "$BASED/base-android.pck" 2>&1 | grep -E "ERROR" | tail -2 || true
    ASSETS+=("$DEST/patch-android.pck")
  fi
  [ -f "$BASED/base-macos.pck" ] || curl -fsSL -o "$BASED/base-macos.pck" "$DL/app-v$BASE_VERSION/base-macos.pck" 2>/dev/null || rm -f "$BASED/base-macos.pck"
  if [ "$LINUX" = 0 ] && [ -f "$BASED/base-macos.pck" ]; then
    echo "== macOS patch"
    "$GODOT" --headless --path . --export-patch "macOS" "$DEST/patch-macos.pck" --patches "$BASED/base-macos.pck" 2>&1 | grep -E "ERROR" | tail -2 || true
    ASSETS+=("$DEST/patch-macos.pck")
  fi
fi

# ---------------------------------------------------------------- version.json (the feed)
PREV="$OUT/version.json"
curl -fsSL -o "$PREV.remote" "$FEED" 2>/dev/null && mv "$PREV.remote" "$PREV" || rm -f "$PREV.remote"
python3 - "$PREV" "$DEST" "$VERSION" "$PATCH" "$BASE_VERSION" "$NOTES" "$DL" "$PAGE" "$LINUX" <<'PY'
import json, os, sys, hashlib, datetime
prev, dest, ver, patch, base, notes, dl, page, linux = sys.argv[1:]
j = json.load(open(prev)) if os.path.exists(prev) else {}
def info(name):
    p = os.path.join(dest, name)
    h = hashlib.sha256(open(p, 'rb').read()).hexdigest()
    return {"url": f"{dl}/app-v{ver}/{name}", "size": os.path.getsize(p), "sha256": h}
lines = [n.strip() for n in notes.split(';') if n.strip()]
today = datetime.date.today().isoformat()
if patch == '0':
    j = {"version": ver, "date": today, "notes": lines, "page": page, "builds": {}}
    for plat, name in [("linux", "ChilozWorld-Linux.deb"), ("linux_zip", "ChilozWorld-Linux.zip"), ("windows", "ChilozWorld-Windows.zip"), ("macos", "ChilozWorld-Mac.zip"), ("android", "ChilozWorld-Android.apk")]:
        if os.path.exists(os.path.join(dest, name)):
            j["builds"][plat] = info(name)
else:
    if j.get("version") != base:
        sys.exit(f"the feed's full build is {j.get('version')}, but this project is {base}: release a full build first")
    files = {"linux": info("patch-desktop.pck")}
    if linux == "0":
        files["windows"] = info("patch-desktop.pck")
    if linux == "0" and "android" in j.get("builds", {}):
        files["android"] = info("patch-android.pck" if os.path.exists(os.path.join(dest, "patch-android.pck")) else "patch-desktop.pck")
    if linux == "0" and "macos" in j.get("builds", {}):
        files["macos"] = info("patch-macos.pck")
    j["patch"] = {"version": ver, "base": base, "date": today, "notes": lines, "files": files}
json.dump(j, open(os.path.join(dest, "version.json"), "w"), indent=1)
json.dump(j, open(prev, "w"), indent=1)
print(json.dumps(j, indent=1))
PY
ASSETS+=("$DEST/version.json")
echo "== built: $DEST"
ls -la "$DEST" | grep -v "^d"

# ---------------------------------------------------------------- publish
if [ "$PUBLISH" = 1 ]; then
  command -v gh >/dev/null || { echo "install the GitHub CLI (gh) and run: gh auth login"; exit 1; }
  TITLE="Chiloz World $VERSION"; [ "$PATCH" = 1 ] && TITLE="$TITLE (update for $BASE_VERSION)"
  BODY="$(python3 -c "import json;j=json.load(open('$DEST/version.json'));n=(j['patch']['notes'] if $PATCH else j['notes']);print('\n'.join('- '+x for x in n) or '-')")"
  gh release create "app-v$VERSION" "${ASSETS[@]}" --repo "$REPO" --title "$TITLE" --notes "$BODY" --latest
  # the feed lives in the repo too (raw.githubusercontent.com: readable from the app and from the download page)
  SHA="$(gh api "repos/$REPO/contents/version.json" -q .sha 2>/dev/null || true)"
  gh api -X PUT "repos/$REPO/contents/version.json" -f message="Chiloz World $VERSION" \
     -f content="$(base64 -w0 "$DEST/version.json")" ${SHA:+-f sha="$SHA"} >/dev/null
  echo "== published: https://github.com/$REPO/releases/tag/app-v$VERSION"
  echo "   feed: $FEED"
fi
