#!/bin/bash
# Push the Developer ID signing material to GitHub Actions secrets.
#
# Run this on the machine that holds the certificate AND its private key, i.e.
# the machine that can sign with it (check: security find-identity -v -p codesigning).
#
# Usage:
#   scripts/setup-ci-signing.sh \
#     --p12 ~/Desktop/developer-id.p12 \
#     --apple-id amirsalaar@gmail.com \
#     --team-id 95865DATRD
#
# Prompts for the .p12 export password and the Apple ID app-specific password.
# Set P12_PASSWORD / APPLE_ID_PASSWORD in the environment to run non-interactively.
set -euo pipefail

REPO="amirsalaar/CuePrompt"
P12_PATH=""
APPLE_ID=""
TEAM_ID=""
DRY_RUN=false

usage() {
  echo "Usage: $0 --p12 <path> --apple-id <email> --team-id <id> [--repo <owner/name>] [--dry-run]"
  echo ""
  echo "  --p12        .p12 export of 'Developer ID Application: <name> (<team>)'"
  echo "  --apple-id   Apple ID used for notarization"
  echo "  --team-id    Apple Developer team ID (the parenthesised suffix on the cert)"
  echo "  --repo       GitHub repo (default: $REPO)"
  echo "  --dry-run    Validate the .p12 only, set no secrets"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
  --p12) P12_PATH="${2:-}"; shift 2 ;;
  --apple-id) APPLE_ID="${2:-}"; shift 2 ;;
  --team-id) TEAM_ID="${2:-}"; shift 2 ;;
  --repo) REPO="${2:-}"; shift 2 ;;
  --dry-run) DRY_RUN=true; shift ;;
  -h | --help) usage; exit 0 ;;
  *) echo "Unknown option: $1"; usage; exit 1 ;;
  esac
done

if [[ -z "$P12_PATH" || -z "$APPLE_ID" || -z "$TEAM_ID" ]]; then
  usage
  exit 1
fi

if [[ ! -f "$P12_PATH" ]]; then
  echo "❌ Not found: $P12_PATH"
  exit 1
fi

if [[ "$DRY_RUN" != "true" ]]; then
  if ! command -v gh >/dev/null 2>&1; then
    echo "❌ gh CLI not installed (brew install gh)"
    exit 1
  fi
  if ! gh auth status >/dev/null 2>&1; then
    echo "❌ gh is not authenticated (gh auth login)"
    exit 1
  fi
fi

P12_PASSWORD="${P12_PASSWORD:-}"
if [[ -z "$P12_PASSWORD" ]]; then
  read -r -s -p ".p12 export password: " P12_PASSWORD
  echo
fi

# Validate the export without importing it anywhere. Homebrew's OpenSSL 3 needs
# -legacy for Keychain-exported .p12 files; macOS's LibreSSL does not accept it,
# so each read is attempted both ways.
read_p12() {
  local flags="$1"
  # shellcheck disable=SC2086
  openssl pkcs12 -in "$P12_PATH" -passin "pass:$P12_PASSWORD" $flags 2>/dev/null
}

read_subject() {
  local subject
  subject=$(read_p12 "-nokeys" | openssl x509 -noout -subject 2>/dev/null)
  if [[ -z "$subject" ]]; then
    subject=$(read_p12 "-legacy -nokeys" | openssl x509 -noout -subject 2>/dev/null)
  fi
  [[ -n "$subject" ]] || return 1
  echo "$subject"
}

has_private_key() {
  local keys
  keys=$(read_p12 "-nocerts -nodes")
  [[ -z "$keys" ]] && keys=$(read_p12 "-legacy -nocerts -nodes")
  grep -q "PRIVATE KEY" <<<"$keys"
}

if ! SUBJECT=$(read_subject); then
  echo "❌ Cannot read the .p12 — wrong password or not a PKCS#12 file."
  exit 1
fi

if ! has_private_key; then
  echo "❌ The .p12 has no private key. Export it from Keychain Access → My Certificates,"
  echo "   not from the Certificates tab, and not the .cer downloaded from the portal."
  exit 1
fi

if ! grep -q "Developer ID Application" <<<"$SUBJECT"; then
  echo "❌ Not a Developer ID Application certificate:"
  echo "   $SUBJECT"
  exit 1
fi

if ! grep -q "$TEAM_ID" <<<"$SUBJECT"; then
  echo "❌ Team ID mismatch. Certificate says:"
  echo "   $SUBJECT"
  echo "   You passed --team-id $TEAM_ID"
  exit 1
fi

if [[ "$DRY_RUN" == "true" ]]; then
  echo "✅ .p12 looks usable: $SUBJECT"
  echo "   (dry run — no secrets set)"
  exit 0
fi

APPLE_ID_PASSWORD="${APPLE_ID_PASSWORD:-}"
if [[ -z "$APPLE_ID_PASSWORD" ]]; then
  read -r -s -p "Apple ID app-specific password (xxxx-xxxx-xxxx-xxxx): " APPLE_ID_PASSWORD
  echo
fi

if ! [[ "$APPLE_ID_PASSWORD" =~ ^[a-z]{4}-[a-z]{4}-[a-z]{4}-[a-z]{4}$ ]]; then
  echo "⚠️  That does not look like an app-specific password (xxxx-xxxx-xxxx-xxxx)."
  echo "   Create one at https://account.apple.com → Sign-In and Security → App-Specific Passwords."
  read -r -p "Continue anyway? [y/N] " confirm
  [[ "$confirm" =~ ^[Yy]$ ]] || exit 1
fi

echo "🔐 Setting secrets on $REPO"

# Values go over stdin so they never appear in `ps` or the shell history.
base64 <"$P12_PATH" | tr -d '\n' | gh secret set DEVELOPER_ID_CERT_BASE64 --repo "$REPO"
echo "  ✓ DEVELOPER_ID_CERT_BASE64"

printf '%s' "$P12_PASSWORD" | gh secret set DEVELOPER_ID_CERT_PASSWORD --repo "$REPO"
echo "  ✓ DEVELOPER_ID_CERT_PASSWORD"

printf '%s' "$APPLE_ID" | gh secret set APPLE_ID --repo "$REPO"
echo "  ✓ APPLE_ID"

printf '%s' "$APPLE_ID_PASSWORD" | gh secret set APPLE_ID_PASSWORD --repo "$REPO"
echo "  ✓ APPLE_ID_PASSWORD"

printf '%s' "$TEAM_ID" | gh secret set APPLE_TEAM_ID --repo "$REPO"
echo "  ✓ APPLE_TEAM_ID"

echo ""
echo "✅ Secrets set. Verify the pipeline without publishing a release:"
echo "   gh workflow run release.yml --repo $REPO -f dry_run=true"
echo "   gh run watch --repo $REPO"
