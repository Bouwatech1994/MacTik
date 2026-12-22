#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

swift build -c release --product MacAppDashboard
BIN="$ROOT/.build/release/MacAppDashboard"
APP="$ROOT/dist/MacTik.app"
ENTITLEMENTS="$ROOT/Resources/MacTik.entitlements"

rm -rf "$ROOT/dist/Mac App Dashboard.app" "$ROOT/dist/MacScope.app" "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/MacAppDashboard"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
# Packaged apps load the logo from Contents/Resources. codesign rejects a .bundle in Contents/MacOS.
cp "$ROOT/Sources/MacAppDashboard/Resources/logo.png" "$APP/Contents/Resources/logo.png"
if [ -d "$ROOT/.build/release/MacAppDashboard_MacAppDashboard.bundle" ]; then
  cp -R "$ROOT/.build/release/MacAppDashboard_MacAppDashboard.bundle" "$APP/Contents/Resources/"
fi

"$ROOT/scripts/sign-app.sh" "$APP" "$ENTITLEMENTS"
echo "Built $APP"
