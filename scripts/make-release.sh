#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${1:-}"
NOTARY_PROFILE="${RESTAGE_NOTARY_PROFILE:-restage}"

if [ -z "$VERSION" ]; then
  echo "usage: make-release.sh <version>   e.g. make-release.sh 0.2.0" >&2
  exit 2
fi

OUT="$ROOT/build/release"
APP="$OUT/restage.app"
ZIP="$OUT/restage-$VERSION-macos.zip"
DMG="$OUT/restage-$VERSION.dmg"

rm -rf "$OUT"
mkdir -p "$OUT"

TEAM_ID="${RESTAGE_TEAM_ID:-6SRJGADD4X}"
IDENTITY="${RESTAGE_SIGN_IDENTITY:-}"
if [ -z "$IDENTITY" ]; then
  IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
    | sed -n "s/.*\"\(Developer ID Application: .* ($TEAM_ID)\)\".*/\1/p" | head -1)"
fi

if [ -n "$IDENTITY" ] && [ "$IDENTITY" != "-" ]; then
  echo "Signing identity: $IDENTITY"
  SIGNED=1
else
  echo "No Developer ID certificate, building adhoc."
  echo "  The recipient has to right-click > Open on first launch."
  IDENTITY="-"
  SIGNED=0
fi

RESTAGE_SIGN_IDENTITY="$IDENTITY" \
RESTAGE_SIGN_OPTIONS="${RESTAGE_SIGN_OPTIONS:---options runtime --timestamp}" \
RESTAGE_VERSION="$VERSION" \
  "$ROOT/scripts/make-app.sh" "$APP"

NOTARIZED=0
if [ "$SIGNED" = "1" ]; then
  if xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
    echo "Notarizing... (Apple's servers do the work, so this takes a few minutes)"
    NOTARY_ZIP="$OUT/notarize.zip"
    ditto -c -k --keepParent "$APP" "$NOTARY_ZIP"
    xcrun notarytool submit "$NOTARY_ZIP" \
      --keychain-profile "$NOTARY_PROFILE" --wait
    rm -f "$NOTARY_ZIP"

    xcrun stapler staple "$APP"
    NOTARIZED=1
  else
    echo "No notarization credentials ($NOTARY_PROFILE), skipping."
    echo "  xcrun notarytool store-credentials $NOTARY_PROFILE --apple-id ... --team-id ... --password ..."
  fi
fi

STAGE="$OUT/dmg"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
if [ -f "$APP/Contents/Resources/restage.icns" ]; then
  cp "$APP/Contents/Resources/restage.icns" "$STAGE/.VolumeIcon.icns"
  if command -v SetFile >/dev/null 2>&1; then
    SetFile -a C "$STAGE" || true
  fi
fi
hdiutil create -quiet -volname "restage" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
rm -rf "$STAGE"

if [ "$SIGNED" = "1" ]; then
  codesign --force --sign "$IDENTITY" --timestamp "$DMG"
  if [ "$NOTARIZED" = "1" ]; then
    xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG"
  fi
fi

ditto -c -k --keepParent "$APP" "$ZIP"

echo
echo "Built:"
echo "  $DMG"
echo "  $ZIP"
codesign --verify --strict "$APP" && echo "Signature verified"

if [ "$NOTARIZED" = "1" ]; then
  spctl --assess --type execute "$APP" && echo "Gatekeeper passed — recipients can open it directly"
else
  echo "Not notarized — recipients need right-click > Open"
fi
