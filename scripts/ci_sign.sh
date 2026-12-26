#!/bin/bash
# Signiert auf GitHub und lässt die App von Apple prüfen. Der Schlüssel liegt dabei nur
# in einem eigenen Schlüsselbund, der danach gelöscht wird.
set -euo pipefail
cd "$(dirname "$0")/.."
# Der Schlüsselbund würde sonst den eigenen verdrängen.
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "Nur für GitHub Actions. Auf dem eigenen Mac: scripts/release.sh" >&2; exit 1; }

for name in CERTIFICATE_P12 CERTIFICATE_PASSWORD NOTARY_KEY_P8 NOTARY_KEY_ID NOTARY_ISSUER_ID SPARKLE_PRIVATE_KEY; do
  [ -n "${!name:-}" ] || { echo "FEHLER: Das Secret $name fehlt. Einrichten mit scripts/setup_signing.sh" >&2; exit 1; }
done

umask 077
WORK=$(mktemp -d)
KEYCHAIN="$WORK/release.keychain-db"
cleanup() {
  security delete-keychain "$KEYCHAIN" 2>/dev/null || true
  rm -rf "$WORK"
}
trap cleanup EXIT

PASSWORD=$(openssl rand -hex 24)
security create-keychain -p "$PASSWORD" "$KEYCHAIN"
security set-keychain-settings -t 7200 "$KEYCHAIN"
security unlock-keychain -p "$PASSWORD" "$KEYCHAIN"
base64 --decode <<<"$CERTIFICATE_P12" > "$WORK/certificate.p12"
security import "$WORK/certificate.p12" -k "$KEYCHAIN" -f pkcs12 -P "$CERTIFICATE_PASSWORD" -T /usr/bin/codesign >/dev/null
rm "$WORK/certificate.p12"
# Ohne das fragt macOS beim Signieren nach einer Bestätigung, die hier niemand gibt.
security set-key-partition-list -S apple-tool:,apple: -s -k "$PASSWORD" "$KEYCHAIN" >/dev/null
security list-keychains -d user -s "$KEYCHAIN"

printf '%s\n' "$NOTARY_KEY_P8" > "$WORK/notary.p8"
printf '%s' "$SPARKLE_PRIVATE_KEY" > "$WORK/sparkle.key"
unset CERTIFICATE_P12 CERTIFICATE_PASSWORD NOTARY_KEY_P8 SPARKLE_PRIVATE_KEY PASSWORD
export SPARKLE_KEY="$WORK/sparkle.key" NOTARY_KEY="$WORK/notary.p8" NOTARY_KEY_ID NOTARY_ISSUER_ID

scripts/release.sh "$1" --only sign
