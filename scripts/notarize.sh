#!/usr/bin/env bash
# Has Apple notarize an app signed with a Developer ID, then attaches
# ("staples") the approval to it, so macOS opens it without a warning, even
# offline:
#
#   ./scripts/notarize.sh build/Emebal.app
#
# Needs a login to the notary service, saved once in the Keychain:
#
#   xcrun notarytool store-credentials emebal --apple-id … --team-id …
set -euo pipefail

APP="${1:-}"
[ -d "$APP" ] || { echo "Usage: $0 <path to the .app>" >&2; exit 1; }
PROFILE="${EMEBAL_NOTARY_PROFILE:-emebal}"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# Apple takes a zip, but the approval is attached to the app itself: zip the
# app again after this script to distribute it.
ditto -c -k --keepParent "$APP" "$TMP/app.zip"
echo "Waiting for Apple to notarize $APP (usually a few minutes)…"
xcrun notarytool submit "$TMP/app.zip" --keychain-profile "$PROFILE" \
  --wait --output-format json >"$TMP/result.json"

# notarytool can succeed even when Apple rejects the app: check the status.
STATUS=$(plutil -extract status raw -o - "$TMP/result.json")
if [ "$STATUS" != Accepted ]; then
  echo "error: Apple didn't notarize the app (status: $STATUS)" >&2
  ID=$(plutil -extract id raw -o - "$TMP/result.json")
  xcrun notarytool log "$ID" --keychain-profile "$PROFILE" >&2 || true
  exit 1
fi

xcrun stapler staple -q "$APP"
xcrun stapler validate -q "$APP"
spctl --assess --type execute "$APP"
echo "Notarized $APP"
