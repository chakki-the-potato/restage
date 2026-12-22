#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="${1:-$ROOT/build/restage.app}"
BUNDLE_ID="com.chakki.restage"
ENTITLEMENTS="$ROOT/scripts/restage.entitlements"
VERSION="${RESTAGE_VERSION:-}"
if [ -z "$VERSION" ]; then
  VERSION="$(git -C "$ROOT" describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)"
fi
VERSION="${VERSION:-0.0.0}"

cd "$ROOT"

SWIFT_FLAGS="${RESTAGE_SWIFT_FLAGS:-}"

swift build -c release --product restage $SWIFT_FLAGS
BINARY="$(swift build -c release --product restage --show-bin-path $SWIFT_FLAGS)/restage"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BINARY" "$APP/Contents/MacOS/restage"

for bundle in "$(dirname "$BINARY")"/*.bundle; do
  [ -e "$bundle" ] || continue
  cp -R "$bundle" "$APP/Contents/Resources/"
done

ICONSET="$ROOT/build/restage.iconset"
rm -rf "$ICONSET"
swift run -c release $SWIFT_FLAGS restage-icon "$ICONSET" >/dev/null
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/restage.icns"
rm -rf "$ICONSET"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleName</key>
  <string>restage</string>
  <key>CFBundleExecutable</key>
  <string>restage</string>
  <key>CFBundleIconFile</key>
  <string>restage</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>$VERSION</string>
  <key>CFBundleVersion</key>
  <string>$VERSION</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleLocalizations</key>
  <array>
    <string>en</string>
    <string>ko</string>
  </array>
  <key>NSAppleEventsUsageDescription</key>
  <string>restage needs automation permission to open browser tabs.</string>
</dict>
</plist>
PLIST

mkdir -p "$APP/Contents/Resources/en.lproj" "$APP/Contents/Resources/ko.lproj"
cat > "$APP/Contents/Resources/en.lproj/InfoPlist.strings" <<'STRINGS'
"NSAppleEventsUsageDescription" = "restage needs automation permission to open browser tabs.";
STRINGS
cat > "$APP/Contents/Resources/ko.lproj/InfoPlist.strings" <<'STRINGS'
"NSAppleEventsUsageDescription" = "브라우저 탭을 열기 위해 자동화 권한이 필요합니다.";
STRINGS

if [ -n "${RESTAGE_SIGN_IDENTITY:-}" ]; then
  IDENTITY="$RESTAGE_SIGN_IDENTITY"
else
  IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
    | sed -n 's/.*"\(.*\)".*/\1/p' | head -1)"
fi

if [ -n "$IDENTITY" ]; then
  codesign --force --sign "$IDENTITY" --identifier "$BUNDLE_ID" \
    --entitlements "$ENTITLEMENTS" ${RESTAGE_SIGN_OPTIONS:-} "$APP"
else
  echo "Warning: no code signing certificate found, signing adhoc."
  echo "         The Accessibility approval drops on every rebuild."
  echo "         Signing into Xcode with an Apple account gives you a free certificate."
  codesign --force --sign - --identifier "$BUNDLE_ID" \
    --entitlements "$ENTITLEMENTS" "$APP"
fi

echo "Built: $APP"
codesign -dv "$APP" 2>&1 | grep -E "Identifier|Signature|Authority" | head -3
