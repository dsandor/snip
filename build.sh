#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

CONFIG="${1:-release}"
VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"
swift build -c "$CONFIG"

APP="$ROOT/Snip.app"
BIN="$ROOT/.build/$CONFIG/Snip"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Snip"
sed "s/__VERSION__/${VERSION}/g" "$ROOT/Info.plist" > "$APP/Contents/Info.plist"

# TCC keys Screen Recording grants to the code-signing identity. Ad-hoc
# signatures change on every rebuild, so Settings can show Snip as allowed
# while the running app is treated as a different client.
IDENTITY="${SNIP_SIGN_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
    IDENTITY="$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development:/ { print $2; exit }')"
fi
if [[ -z "$IDENTITY" ]]; then
    IDENTITY="$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application:/ { print $2; exit }')"
fi
if [[ -z "$IDENTITY" ]]; then
    IDENTITY="-"
    echo "warning: no Apple signing identity found; falling back to ad-hoc signing" >&2
fi

codesign --force --deep --sign "$IDENTITY" --identifier com.snip.app "$APP" >/dev/null
echo "Signed with: $IDENTITY"
echo "Built $APP"
