#!/bin/zsh
set -euo pipefail

APP="${1:-}"
ENTITLEMENTS="${2:-}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

if [[ -z "$APP" || ! -d "$APP" ]]; then
  echo "Usage: $0 /path/to/MacTik.app [entitlements]" >&2
  exit 1
fi
if [[ -z "$ENTITLEMENTS" ]]; then
  ENTITLEMENTS="$ROOT/Resources/MacTik.entitlements"
fi

resolve_identity() {
  if [[ -n "${MACTIK_SIGN_IDENTITY:-}" ]]; then
    echo "$MACTIK_SIGN_IDENTITY"
    return
  fi
  local found
  found="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application:.*\)"/\1/p' | head -1)"
  if [[ -n "$found" ]]; then
    echo "$found"
    return
  fi
  print -r -- "-"
}

IDENTITY="$(resolve_identity)"
SIGN_ARGS=(--force --options runtime --entitlements "$ENTITLEMENTS" --sign "$IDENTITY")

if [[ "$IDENTITY" == "-" ]]; then
  echo "No Developer ID Application identity found. Signing ad-hoc for local use."
  SIGN_ARGS+=(--timestamp=none)
else
  echo "Signing with: $IDENTITY"
  SIGN_ARGS+=(--timestamp)
fi

# Sign nested Mach-O files first, then the bundle. --deep is intentionally unused.
while IFS= read -r -d '' binary; do
  if file "$binary" | grep -q "Mach-O"; then
    codesign "${SIGN_ARGS[@]}" "$binary"
  fi
done < <(find "$APP/Contents" -type f \( -perm -111 -o -name "*.dylib" \) -print0)

codesign "${SIGN_ARGS[@]}" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
