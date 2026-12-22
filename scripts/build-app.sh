#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
swift build -c release --product MacAppDashboard
BIN="$ROOT/.build/release/MacAppDashboard"
APP="$ROOT/dist/MacTik.app"
rm -rf "$ROOT/dist/Mac App Dashboard.app" "$ROOT/dist/MacScope.app" "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/MacAppDashboard"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
# SwiftPM resource bundle for the in-app logo
if [ -d "$ROOT/.build/release/MacAppDashboard_MacAppDashboard.bundle" ]; then
  cp -R "$ROOT/.build/release/MacAppDashboard_MacAppDashboard.bundle" "$APP/Contents/Resources/"
  cp -R "$ROOT/.build/release/MacAppDashboard_MacAppDashboard.bundle" "$APP/Contents/MacOS/"
fi
echo "Built $APP"
