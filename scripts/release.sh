#!/bin/bash
# Baut eine neue Version, lässt sie von Apple prüfen und veröffentlicht sie auf GitHub.
#
#   scripts/release.sh 1.2.0 --dry-run   nur testen, bauen und packen
#   scripts/release.sh 1.2.0             dazu Prüfung durch Apple, Tag und Release
#   scripts/release.sh 1.2.0 --only …    nur ein Schritt: build, sign oder publish
#
# Normalerweise startet GitHub die drei Schritte einzeln (.github/workflows/release.yml).
# So sehen Tests und Build das Zertifikat nie. Was auf dem eigenen Mac dafür nötig
# ist, steht in der README.
set -euo pipefail
cd "$(dirname "$0")/.."

# Nie mit einer Beta von Xcode veröffentlichen, auch wenn gerade eine ausgewählt ist.
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

CONFIG=Config/Base.xcconfig
PROFILE="${NOTARY_PROFILE:-BetterTrackpad}"
# Zwischenstand: gebaut, aber noch ohne Developer ID.
UNSIGNED=build/Unsigned.noindex/BetterTrackpad.zip
# Inhalt des DMG. „.noindex“ hält die Kopie aus Spotlight heraus.
STAGE=build/Staging.noindex
APP="$STAGE/Better Trackpad.app"
# Nicht direkt in dist/, dort läuft vielleicht gerade die eigene App.
OUT=dist/release
# Feste Namen, damit der Link auf „releases/latest/download“ immer stimmt.
DMG="$OUT/BetterTrackpad.dmg"
ZIP="$OUT/BetterTrackpad.zip"
# Daraus erfährt Sparkle in der App von neuen Versionen.
APPCAST="$OUT/appcast.xml"
RELEASES=https://github.com/elixss/BetterTrackpad/releases
# Dieselbe Version wie in Package.swift und im Xcode-Projekt, samt Prüfsumme von GitHub.
SPARKLE=2.11.1
SPARKLE_SHA=d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98

fail() { echo "FEHLER: $*" >&2; exit 1; }
step() { printf '\n==> %s\n' "$*"; }
setting() { sed -nE "s/^$1 = (.*)$/\1/p" "$CONFIG"; }

VERSION="${1:-}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] ||
  fail "Aufruf: scripts/release.sh 1.2.0 [--dry-run | --only build|sign|publish]"
BUILDING=false SIGNING=false PUBLISHING=false DRY_RUN=false
case "${2:-} ${3:-}" in
  " ") BUILDING=true SIGNING=true PUBLISHING=true ;;
  "--dry-run ") BUILDING=true DRY_RUN=true ;;
  "--only build") BUILDING=true ;;
  "--only sign") SIGNING=true ;;
  "--only publish") PUBLISHING=true ;;
  *) fail "Unbekannte Option: ${*:2}" ;;
esac
TAG="v$VERSION"

# --- Erst alles prüfen, dann erst etwas verändern ------------------------------------

step "Voraussetzungen prüfen"
OLD=$(setting MARKETING_VERSION)
BUILD=$(setting CURRENT_PROJECT_VERSION)
[ "$(printf '%s\n%s\n' "$OLD" "$VERSION" | sort -V | tail -1)" = "$VERSION" ] ||
  fail "$VERSION ist älter als die aktuelle Version $OLD."
# Gleich ist erlaubt, falls ein früherer Versuch nach dem Hochzählen abgebrochen ist.
[ "$VERSION" = "$OLD" ] || BUILD=$((BUILD + 1))

NOTES=$(awk -v head="## $VERSION" '
  /^## / { on = ($0 == head || index($0, head " ") == 1); next } on' CHANGELOG.md)
[ -n "${NOTES//[[:space:]]/}" ] || fail "In CHANGELOG.md fehlt ein Abschnitt „## ${VERSION}“."

if $PUBLISHING; then
  gh auth status >/dev/null 2>&1 || fail "Nicht bei GitHub angemeldet. Einmal ausführen: gh auth login"
  [ "$(git branch --show-current)" = main ] || fail "Releases entstehen nur auf dem Branch main."
  [ -z "$(git status --porcelain)" ] || fail "Es gibt Änderungen, die noch nicht committet sind."
  git fetch --quiet --tags origin
  [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] ||
    fail "main ist nicht auf dem Stand von GitHub. Zuerst git pull oder git push."
fi
if ! $DRY_RUN && git rev-parse --quiet --verify "refs/tags/$TAG" >/dev/null; then
  fail "$TAG gibt es schon."
fi

if $BUILDING; then
  [ -d "$DEVELOPER_DIR" ] || fail "Xcode fehlt: $DEVELOPER_DIR"
  SDK=$(xcrun --sdk macosx --show-sdk-version)
  [ "${SDK%%.*}" -ge 27 ] || fail "Nötig ist das macOS-27-SDK (Xcode 27), gefunden: $SDK."
fi

if $SIGNING; then
  # Prüfsumme des Zertifikats, sie ist auch bei mehreren eindeutig.
  IDENTITY=$(security find-identity -v -p codesigning |
    awk '/"Developer ID Application: / && !found { print $2; found = 1 }')
  [ -n "$IDENTITY" ] ||
    fail "Das Zertifikat „Developer ID Application“ fehlt (Xcode → Settings → Accounts → Manage Certificates)."
  # Auf GitHub ein API-Schlüssel, auf dem eigenen Mac der Zugang aus dem Schlüsselbund.
  if [ -n "${NOTARY_KEY:-}" ]; then
    NOTARY=(--key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID")
  else
    NOTARY=(--keychain-profile "$PROFILE")
  fi
  xcrun notarytool history "${NOTARY[@]}" >/dev/null 2>&1 ||
    fail "Der Zugang zur Prüfung fehlt oder gilt nicht mehr. Einmal ausführen: xcrun notarytool store-credentials $PROFILE"
fi
echo "Version $VERSION ($BUILD), bisher $OLD"

# --- Testen und bauen ----------------------------------------------------------------

if $BUILDING; then
  XCODEBUILD=(xcodebuild -quiet -project BetterTrackpad.xcodeproj -scheme BetterTrackpad
    -destination "platform=macOS,arch=arm64" -derivedDataPath build/Release.noindex)

  step "Testen"
  "${XCODEBUILD[@]}" test

  step "Bauen (macOS-SDK $SDK)"
  "${XCODEBUILD[@]}" -configuration Release \
    MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" \
    UPDATE_FEED_URL="$RELEASES/latest/download/appcast.xml" \
    ENABLE_HARDENED_RUNTIME=YES CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= build
  rm -rf "$(dirname "$UNSIGNED")"
  mkdir -p "$(dirname "$UNSIGNED")"
  ditto -c -k --keepParent "build/Release.noindex/Build/Products/Release/Better Trackpad.app" "$UNSIGNED"
fi

# Unterschreibt das ZIP für Sparkle und beschreibt die Version in der appcast.xml.
write_appcast() {
  local tools=build/Sparkle.noindex key signature
  if [ -n "${SPARKLE_KEY:-}" ]; then key=(--ed-key-file "$SPARKLE_KEY"); else key=(--account better-trackpad); fi
  rm -rf "$tools"
  mkdir -p "$tools"
  curl -fsSL -o "$tools/Sparkle.tar.xz" \
    "https://github.com/sparkle-project/Sparkle/releases/download/$SPARKLE/Sparkle-$SPARKLE.tar.xz"
  shasum -a 256 --check --status <<<"$SPARKLE_SHA  $tools/Sparkle.tar.xz" ||
    fail "Die Prüfsumme von Sparkle $SPARKLE stimmt nicht."
  tar -xf "$tools/Sparkle.tar.xz" -C "$tools" ./bin/sign_update
  signature=$("$tools/bin/sign_update" "${key[@]}" -p "$ZIP")
  # Passt der Schlüssel nicht zur App, nähme sie nie wieder ein Update an.
  xcrun swift scripts/check_update.swift "$ZIP" "$signature" \
    "$(/usr/libexec/PlistBuddy -c "Print SUPublicEDKey" "$APP/Contents/Info.plist")" ||
    fail "Die Unterschrift des Updates passt nicht zum Schlüssel in der App."
  cat > "$APPCAST" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Better Trackpad</title>
    <item>
      <title>$VERSION</title>
      <link>$RELEASES/tag/$TAG</link>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$APP/Contents/Info.plist")</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$(/usr/libexec/PlistBuddy -c "Print LSMinimumSystemVersion" "$APP/Contents/Info.plist")</sparkle:minimumSystemVersion>
      <sparkle:hardwareRequirements>arm64</sparkle:hardwareRequirements>
      <description sparkle:format="markdown"><![CDATA[${NOTES//]]>/]] >}]]></description>
      <enclosure url="$RELEASES/download/$TAG/$(basename "$ZIP")" length="$(stat -f %z "$ZIP")"
        type="application/octet-stream" sparkle:edSignature="$signature"/>
    </item>
  </channel>
</rss>
XML
  xmllint --noout "$APPCAST"
}

# --- Signieren, von Apple prüfen lassen und packen -----------------------------------

# Ohne diese Prüfung blockiert macOS die App bei anderen beim ersten Start.
notarize() {
  local result status
  result=$(xcrun notarytool submit "$1" "${NOTARY[@]}" --wait --output-format json) ||
    fail "Das Hochladen zu Apple hat nicht geklappt."
  status=$(plutil -extract status raw -o - - <<<"$result")
  [ "$status" = Accepted ] && return
  xcrun notarytool log "$(plutil -extract id raw -o - - <<<"$result")" "${NOTARY[@]}" >&2 || true
  fail "Apple hat $(basename "$1") abgelehnt (Status: $status)."
}

if $SIGNING || $DRY_RUN; then
  [ -f "$UNSIGNED" ] || fail "Es gibt noch keine gebaute App. Zuerst: scripts/release.sh $VERSION --only build"
  rm -rf "$STAGE" "$OUT"
  mkdir -p "$STAGE" "$OUT"
  ditto -x -k "$UNSIGNED" "$STAGE"
  BUILT=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
  [ "$BUILT" = "$VERSION" ] || fail "Die gebaute App meldet Version $BUILT."

  if $SIGNING; then
    step "Signieren"
    # Von innen nach außen, sonst passt die Signatur der App nicht mehr.
    HELPERS="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
    codesign --force --sign "$IDENTITY" --timestamp --options runtime --preserve-metadata=entitlements \
      "$HELPERS/XPCServices/Downloader.xpc"
    codesign --force --sign "$IDENTITY" --timestamp --options runtime \
      "$HELPERS/XPCServices/Installer.xpc" "$HELPERS/Autoupdate" "$HELPERS/Updater.app"
    codesign --force --sign "$IDENTITY" --timestamp --options runtime "$APP/Contents/Frameworks/"*.framework
    codesign --force --sign "$IDENTITY" --timestamp --options runtime "$APP"
  fi
  codesign --verify --deep --strict "$APP"

  if $SIGNING; then
    step "App von Apple prüfen lassen (dauert meist ein paar Minuten)"
    ditto -c -k --keepParent "$APP" "$ZIP"
    notarize "$ZIP"
    xcrun stapler staple -q "$APP"
    rm "$ZIP"
  fi

  step "Packen"
  ditto -c -k --keepParent "$APP" "$ZIP"
  ln -s /Applications "$STAGE/Applications"
  # Fertig gestaltet von scripts/make_installer.py.
  cp Config/Installer/background.tiff "$STAGE/.background.tiff"
  cp Config/Installer/layout.DS_Store "$STAGE/.DS_Store"
  hdiutil create -quiet -volname "Better Trackpad" -srcfolder "$STAGE" -format UDZO "$DMG"

  if $SIGNING; then
    codesign --sign "$IDENTITY" --timestamp "$DMG"
    step "DMG von Apple prüfen lassen"
    notarize "$DMG"
    xcrun stapler staple -q "$DMG"
    spctl --assess --type execute "$APP"
    spctl --assess --type open --context context:primary-signature "$DMG"

    step "Update unterschreiben"
    write_appcast
  fi
fi

if $DRY_RUN; then
  step "Probelauf fertig"
  ls -lh "$DMG" "$ZIP" | awk '{ print $5 "\t" $NF }'
  echo "Nicht von Apple geprüft und nicht veröffentlicht, also nur für diesen Mac."
fi

# --- Veröffentlichen (läuft auf GitHub unter Linux) ----------------------------------

if $PUBLISHING; then
  step "Veröffentlichen"
  [ -f "$DMG" ] && [ -f "$ZIP" ] && [ -f "$APPCAST" ] || fail "DMG, ZIP oder appcast.xml fehlt in $OUT."
  perl -pi -e "s/^(MARKETING_VERSION = ).*/\${1}$VERSION/; s/^(CURRENT_PROJECT_VERSION = ).*/\${1}$BUILD/" "$CONFIG"
  git diff --quiet -- "$CONFIG" || git commit --quiet --message "Release $VERSION" -- "$CONFIG"
  git tag --annotate "$TAG" --message "Better Trackpad $VERSION"
  git push --quiet --atomic origin main "$TAG"
  # gh lädt erst die Dateien hoch und schaltet das Release danach frei.
  echo "$NOTES" > "$OUT/notes.md"
  PUBLISH=(gh release create "$TAG" "$DMG" "$ZIP" "$APPCAST" --verify-tag
    --title "Better Trackpad $VERSION Beta" --notes-file "$OUT/notes.md")
  "${PUBLISH[@]}" ||
    fail "$TAG ist auf GitHub, aber das Release fehlt noch. Nachholen mit: $(printf '%q ' "${PUBLISH[@]}")"
fi
