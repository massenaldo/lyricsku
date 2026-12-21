#!/usr/bin/env bash
# Build LyricsKu.app (arm64), ad-hoc sign it, verify the signature, zip it (spec 9).
# Runs in CI and on the owner's Mac:  ./packaging/make_app.sh  [output dir, default: dist]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/dist}"
PLIST="$ROOT/packaging/Info.plist"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
APP="$OUT/LyricsKu.app"
ZIP_NAME="LyricsKu-$VERSION-arm64.zip"

echo "Building LyricsKu $VERSION (arm64)"
cd "$ROOT"
swift build -c release --arch arm64 --product LyricsKu
BIN_DIR="$(swift build -c release --arch arm64 --show-bin-path)"

rm -rf "$APP" "$OUT/$ZIP_NAME" "$OUT/SHA256SUMS.txt"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/LyricsKu" "$APP/Contents/MacOS/LyricsKu"
cp "$PLIST" "$APP/Contents/Info.plist"
# snippet.js arrives in T4; copy it once it exists.
if [[ -f "$ROOT/Sources/LyricsKu/Chrome/snippet.js" ]]; then
  cp "$ROOT/Sources/LyricsKu/Chrome/snippet.js" "$APP/Contents/Resources/snippet.js"
fi

echo "Architectures: $(lipo -archs "$APP/Contents/MacOS/LyricsKu")"

codesign --force --sign - --timestamp=none "$APP"
codesign --verify --strict --verbose=2 "$APP"
echo "codesign --verify passed"

cd "$OUT"
ditto -c -k --norsrc --keepParent LyricsKu.app "$ZIP_NAME"
shasum -a 256 "$ZIP_NAME" > SHA256SUMS.txt
cat SHA256SUMS.txt
echo "Done: $OUT/$ZIP_NAME"
