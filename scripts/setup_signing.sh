#!/bin/bash
# Richtet das Signieren auf GitHub ein. Einmal ausführen, danach nur wieder, wenn das
# Zertifikat oder der API-Schlüssel erneuert wird.
#
# Der Schlüssel zum Zertifikat entsteht hier, geht verschlüsselt an GitHub und wird dann
# auf diesem Mac gelöscht. Abbrechen ist erlaubt, der nächste Start macht dort weiter.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

ENVIRONMENT=release
WORK="$HOME/Library/Application Support/BetterTrackpad Signing"
KEY="$WORK/key.pem"
CSR="$WORK/BetterTrackpad.certSigningRequest"
# Das von macOS, denn neuere Versionen schreiben .p12-Dateien, die macOS nicht lesen kann.
OPENSSL=/usr/bin/openssl

fail() { echo "FEHLER: $*" >&2; exit 1; }
step() { printf '\n==> %s\n' "$*"; }
# shellcheck disable=SC2162  # Ohne -r, damit Leerzeichen in hineingezogenen Pfaden richtig ankommen.
ask() { read -p "$1: " "$2" || fail "Abgebrochen."; }

gh auth status >/dev/null 2>&1 || fail "Nicht bei GitHub angemeldet. Einmal ausführen: gh auth login"
REPO=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
[ "$(gh api "repos/$REPO" --jq .visibility)" = public ] ||
  fail "$REPO ist noch privat. Dort kann GitHub die Secrets im Gratis-Tarif nicht hinter eine Bestätigung stellen."

step "$REPO absichern"
# Nur Aktionen von GitHub selbst, und nur auf einen Commit festgelegt.
gh api --silent -X PUT "repos/$REPO/actions/permissions" \
  -F enabled=true -f allowed_actions=selected -F sha_pinning_required=true
gh api --silent -X PUT "repos/$REPO/actions/permissions/selected-actions" \
  -F github_owned_allowed=true -F verified_allowed=false
# Dateien und Tag eines Releases lassen sich nach dem Veröffentlichen nicht mehr austauschen.
gh api --silent -X PUT "repos/$REPO/immutable-releases"
RULES=$(gh api "repos/$REPO/rulesets" --jq '.[].name')
if ! grep -qx "Protect main" <<<"$RULES"; then
  gh api --silent -X POST "repos/$REPO/rulesets" --input - <<<'{
    "name": "Protect main", "target": "branch", "enforcement": "active",
    "conditions": {"ref_name": {"include": ["~DEFAULT_BRANCH"], "exclude": []}},
    "rules": [{"type": "deletion"}, {"type": "non_fast_forward"}]}'
fi
# Secrets nur für main und erst nach einer Bestätigung.
gh api --silent -X PUT "repos/$REPO/environments/$ENVIRONMENT" --input - <<<"{
  \"reviewers\": [{\"type\": \"User\", \"id\": $(gh api user --jq .id)}],
  \"deployment_branch_policy\": {\"protected_branches\": false, \"custom_branch_policies\": true}}"
BRANCHES="repos/$REPO/environments/$ENVIRONMENT/deployment-branch-policies"
[ -n "$(gh api "$BRANCHES" --jq '.branch_policies[].name')" ] ||
  gh api --silent -X POST "$BRANCHES" -f name=main -f type=branch
# Nicht darauf verlassen, sondern nachsehen, bevor ein Schlüssel hochgeladen wird.
[ "$(gh api "$BRANCHES" --jq '[.branch_policies[].name] | join(" ")')" = main ] ||
  fail "Die Umgebung „${ENVIRONMENT}“ ist nicht auf main beschränkt."
[ "$(gh api "repos/$REPO/environments/$ENVIRONMENT" \
  --jq '[.protection_rules[] | select(.type == "required_reviewers") | .reviewers[]] | length')" -gt 0 ] ||
  fail "Die Umgebung „${ENVIRONMENT}“ verlangt keine Bestätigung."
echo "Erledigt."

step "Zertifikat"
mkdir -p "$WORK"
[ -f "$KEY" ] && [ -f "$CSR" ] ||
  "$OPENSSL" req -new -newkey rsa:2048 -nodes -sha256 -subj "/CN=Better Trackpad Release" \
    -keyout "$KEY" -out "$CSR" 2>/dev/null
cat <<TEXT
Im Browser anlegen (nur der Inhaber des Developer-Accounts kann das):
  1. „Developer ID Application“ wählen, bei der Sub-CA „G2“
  2. Diese Datei hochladen, sie wird im Finder angezeigt:
     $CSR
  3. Das Zertifikat (.cer) herunterladen
TEXT
open -R "$CSR"
open "https://developer.apple.com/account/resources/certificates/add"
ask "Die .cer-Datei hierher ziehen und Enter drücken" CER
[ -f "$CER" ] || fail "Datei nicht gefunden: $CER"
"$OPENSSL" x509 -inform DER -in "$CER" -out "$WORK/cert.pem" 2>/dev/null || fail "Das ist kein Zertifikat: $CER"
[[ "$("$OPENSSL" x509 -in "$WORK/cert.pem" -noout -subject)" == *"Developer ID Application: "* ]] ||
  fail "Das ist kein Zertifikat vom Typ „Developer ID Application“."
[ "$("$OPENSSL" x509 -in "$WORK/cert.pem" -noout -pubkey)" = "$("$OPENSSL" pkey -in "$KEY" -pubout)" ] ||
  fail "Das Zertifikat gehört nicht zu dieser Anfrage: $CSR"
apple_ca() { curl -fsS "https://www.apple.com/$1" | "$OPENSSL" x509 -inform DER; }
apple_ca certificateauthority/DeveloperIDG2CA.cer > "$WORK/ca.pem"
{ cat "$WORK/ca.pem"; apple_ca appleca/AppleIncRootCertificate.cer; } > "$WORK/chain.pem"
# OpenSSL kennt Apples eigene Erweiterungen nicht, sie sind aber als „kritisch“ markiert.
"$OPENSSL" verify -ignore_critical -CAfile "$WORK/chain.pem" "$WORK/cert.pem" >/dev/null 2>&1 ||
  fail "Das Zertifikat stammt nicht von der Sub-CA „G2“ oder ist abgelaufen."
echo "Passt."

step "API-Schlüssel für die Prüfung durch Apple"
cat <<TEXT
Im Browser unter „Team Keys“ anlegen, die Rolle „Developer“ reicht.
Die Datei (.p8) lässt sich nur einmal herunterladen.
TEXT
open "https://appstoreconnect.apple.com/access/integrations/api"
ask "Die .p8-Datei hierher ziehen und Enter drücken" P8
[ -f "$P8" ] || fail "Datei nicht gefunden: $P8"
ask "Key ID (steht neben dem Schlüssel)" KEY_ID
ask "Issuer ID (steht über der Liste)" ISSUER_ID
xcrun notarytool history --key "$P8" --key-id "$KEY_ID" --issuer "$ISSUER_ID" >/dev/null ||
  fail "Apple nimmt den Schlüssel nicht an."
echo "Passt."

step "Secrets hinterlegen"
PASSWORD=$("$OPENSSL" rand -hex 24)
"$OPENSSL" pkcs12 -export -name "Better Trackpad Release" -inkey "$KEY" -in "$WORK/cert.pem" \
  -certfile "$WORK/ca.pem" -out "$WORK/certificate.p12" -passout "pass:$PASSWORD"
secret() { gh secret set "$1" --repo "$REPO" --env "$ENVIRONMENT"; }
base64 -i "$WORK/certificate.p12" | secret CERTIFICATE_P12
printf %s "$PASSWORD" | secret CERTIFICATE_PASSWORD
secret NOTARY_KEY_P8 < "$P8"
printf %s "$KEY_ID" | secret NOTARY_KEY_ID
printf %s "$ISSUER_ID" | secret NOTARY_ISSUER_ID
rm -rf "$WORK"

step "Fertig"
cat <<TEXT
Der Schlüssel zum Zertifikat liegt jetzt nur noch bei GitHub.
Die .p8-Datei bitte löschen oder in einen Passwortmanager legen:
  $P8
TEXT
