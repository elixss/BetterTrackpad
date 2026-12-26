#!/bin/bash
# Startet die gebaute App, macht Bilder aller Oberflächen und misst den Leerlauf.
set -uo pipefail
cd "$(dirname "$0")/.."
BIN="$PWD/dist/Better Trackpad.app/Contents/MacOS/BetterTrackpad"
OUT=dist/screenshots
mkdir -p "$OUT"
failed=0

# Buntes Hintergrundbild, damit man die Glaseffekte beurteilen kann.
WALLPAPER=$(find '/System/Library/Desktop Pictures' -maxdepth 1 -name '*.heic' | head -1)
osascript -e "tell application \"System Events\" to tell every desktop to set picture to \"$WALLPAPER\"" || true

for demo in welcome access login agents preset mode apps tutorial "done" editor settings volume seek timer grid windows presets; do
  "$BIN" --demo "$demo" 2> "$OUT/$demo.log" &
  pid=$!
  sleep 4
  screencapture -x "$OUT/$demo.png" || echo "Kein Bildschirmfoto für $demo"
  kill -0 "$pid" 2>/dev/null || { echo "FEHLER: Absturz bei $demo"; failed=1; }
  kill "$pid" 2>/dev/null
  wait "$pid" 2>/dev/null
done

"$BIN" --demo check || failed=1

echo "Makros mit gehaltener Cmd-Taste:"
swiftc scripts/macro_check.swift -o dist/macro_check && dist/macro_check "$BIN"

echo "Mikrofon aus und wieder an (Pegel davor, stumm, danach):"
level() { osascript -e 'input volume of (get volume settings)'; }
items() { osascript -e 'tell application "System Events" to tell (first process whose name is "BetterTrackpad") to get help of menu bar items of every menu bar'; }
for _ in 1 2; do level; "$BIN" --demo muteMicrophone & sleep 3; items; wait $!; done; level

# „idle“ ist keine Oberfläche: Die App läuft dann nur in der Menüleiste.
"$BIN" --demo idle &
pid=$!
sleep 8
before=$(ps -o time= -p "$pid")
sleep 10
echo "CPU-Zeit vorher/nachher (10 s Leerlauf): $before / $(ps -o time= -p "$pid")"
footprint "$pid" 2>/dev/null | grep -m1 -i footprint
kill "$pid"

FRAMEWORK="$PWD/dist/Better Trackpad.app/Contents/Frameworks/MediaRemoteAdapter.framework"
echo "Medien-Adapter (null = gerade läuft nichts):"
/usr/bin/perl "$PWD/dist/Better Trackpad.app/Contents/Resources/mediaremote-adapter.pl" \
  "$FRAMEWORK" get --now --no-artwork || failed=1

for symbol in MultitouchSupport:MTDeviceCreateList MultitouchSupport:MTRegisterContactFrameCallback \
  MultitouchSupport:MTDeviceStart MultitouchSupport:MTDeviceGetSensorSurfaceDimensions \
  DisplayServices:DisplayServicesSetBrightness SkyLight:SLSSetAppearanceThemeLegacy \
  login:SACLockScreenImmediate; do
  lib="${symbol%%:*}"; name="${symbol##*:}"
  /usr/bin/python3 - "$lib" "$name" <<'PY'
import ctypes, sys
lib, name = sys.argv[1:]
found = hasattr(ctypes.CDLL(f"/System/Library/PrivateFrameworks/{lib}.framework/{lib}"), name)
print("vorhanden" if found else "FEHLT", lib, name)
PY
done
/usr/bin/python3 -c 'import ctypes; print("CoreDock:", hasattr(ctypes.CDLL("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"), "CoreDockSendNotification"))'
exit $failed
