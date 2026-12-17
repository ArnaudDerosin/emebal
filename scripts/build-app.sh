#!/usr/bin/env bash
# Builds Emebal in release mode and wraps the binary into build/Emebal.app.
# A menu-bar app needs a real .app bundle (Info.plist with LSUIElement), which
# `swift build` alone does not produce.
#
# With --install, moves the app to /Applications and opens it from there.
set -euo pipefail

INSTALL=false
case "${1:-}" in
  "") ;;
  --install) INSTALL=true ;;
  *) echo "Usage: $0 [--install]" >&2; exit 1 ;;
esac

cd "$(dirname "$0")/.."

swift build -c release

APP="build/Emebal.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$(swift build -c release --show-bin-path)/Emebal" "$APP/Contents/MacOS/Emebal"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/Emebal.icns "$APP/Contents/Resources/Emebal.icns"
# One folder per language (en.lproj, ja.lproj…): macOS picks the one matching
# the user's language, so adding a language needs no code change.
cp -R Resources/Localization/*.lproj "$APP/Contents/Resources/"

# Emebal's accent color, its clay: with the Mac's accent color set to
# Multicolor (the default), menus, selections and focus rings use it instead
# of blue. Compiling the asset catalog needs Xcode; without it, they stay blue.
if ACTOOL="$(xcrun --find actool 2>/dev/null)"; then
  "$ACTOOL" Resources/Assets.xcassets --compile "$APP/Contents/Resources" \
    --platform macosx --minimum-deployment-target 15.0 \
    --output-partial-info-plist "$(mktemp -t emebal-assets)" >/dev/null
else
  echo "warning: actool not found (install Xcode): building without the accent color" >&2
fi

# macOS ties the Accessibility and Screen Recording permissions to the app's
# signature. The releases' Developer ID, used when this Mac has it, keeps them
# from one version to the next. Otherwise the app is signed ad hoc, which
# changes on every build, so the permissions are lost after each rebuild. Set
# EMEBAL_SIGN_IDENTITY to another code-signing identity (for example a
# self-signed "Emebal Local Signing" certificate) to keep them, or to - to
# sign ad hoc.
DEVELOPER_ID="Developer ID Application: Arnaud Derosin (GW39W7Y4AY)"
if [ -n "${EMEBAL_SIGN_IDENTITY:-}" ]; then
  IDENTITY="$EMEBAL_SIGN_IDENTITY"
elif [[ "$(security find-identity -v -p codesigning)" == *"\"$DEVELOPER_ID\""* ]]; then
  IDENTITY="$DEVELOPER_ID"
else
  IDENTITY="-"
fi

case "$IDENTITY" in
  # Apple only notarizes apps with the hardened runtime and a secure timestamp.
  "Developer ID Application:"*)
    codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP" ;;
  *) codesign --force --sign "$IDENTITY" "$APP" ;;
esac

if [ "$IDENTITY" = "-" ]; then
  echo "Built $APP (ad-hoc signed: re-allow its permissions after each rebuild)"
else
  echo "Built $APP (signed with \"$IDENTITY\")"
fi

if [ "$INSTALL" = true ]; then
  # Quit the running copy, then move (not copy) the app, so /Applications holds
  # the only one: two copies with the same bundle ID confuse macOS about which
  # one is Emebal, for example which icon System Settings shows.
  if pgrep -xq -u "$USER" Emebal; then
    osascript -e 'quit app id "io.github.arnaudderosin.emebal"' || true
    while pgrep -xq -u "$USER" Emebal; do sleep 0.2; done
  fi
  rm -rf /Applications/Emebal.app
  mv "$APP" /Applications/Emebal.app
  open /Applications/Emebal.app
  echo "Installed /Applications/Emebal.app"
fi
