#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

APP="$ROOT/dist/MacTik.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Resources/Info.plist")"
ZIP="$ROOT/dist/MacTik-${VERSION}-macos-arm64.zip"
SUBMIT_ZIP="$ROOT/dist/MacTik-notarize.zip"
PROFILE="${MACTIK_NOTARY_PROFILE:-mactik-notary}"

if [[ ! -d "$APP" ]]; then
  echo "Build the app first: ./scripts/build-app.sh" >&2
  exit 1
fi

IDENTITY="$(codesign -dv --verbose=2 "$APP" 2>&1 | sed -n 's/^Authority=\(Developer ID Application:.*\)$/\1/p' | head -1)"
if [[ -z "$IDENTITY" ]]; then
  echo "MacTik.app is not signed with Developer ID Application." >&2
  echo "Install that certificate, then rebuild with ./scripts/build-app.sh" >&2
  exit 1
fi

if codesign -dv --verbose=2 "$APP" 2>&1 | grep -q "Signature=adhoc"; then
  echo "Ad-hoc signatures cannot be notarized." >&2
  exit 1
fi

notary_submit() {
  if [[ -n "${MACTIK_NOTARY_KEY:-}" && -n "${MACTIK_NOTARY_KEY_ID:-}" && -n "${MACTIK_NOTARY_ISSUER:-}" ]]; then
    xcrun notarytool submit "$SUBMIT_ZIP" \
      --key "$MACTIK_NOTARY_KEY" \
      --key-id "$MACTIK_NOTARY_KEY_ID" \
      --issuer "$MACTIK_NOTARY_ISSUER" \
      --wait
    return
  fi
  if [[ -n "${APPLE_ID:-}" && -n "${APPLE_TEAM_ID:-}" && -n "${APPLE_APP_SPECIFIC_PASSWORD:-}" ]]; then
    xcrun notarytool submit "$SUBMIT_ZIP" \
      --apple-id "$APPLE_ID" \
      --team-id "$APPLE_TEAM_ID" \
      --password "$APPLE_APP_SPECIFIC_PASSWORD" \
      --wait
    return
  fi
  xcrun notarytool submit "$SUBMIT_ZIP" --keychain-profile "$PROFILE" --wait
}

rm -f "$SUBMIT_ZIP"
ditto -c -k --keepParent "$APP" "$SUBMIT_ZIP"

echo "Submitting $SUBMIT_ZIP to Apple notary service..."
notary_submit

xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute --verbose=2 "$APP"

rm -f "$ZIP" "$SUBMIT_ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
echo "Notarized and stapled: $APP"
echo "GitHub download: $ZIP"
