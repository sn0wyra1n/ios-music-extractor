#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

swift build -c release --product iOSMusicExtractor

APP_NAME="iOS Music Extractor"
APP_DIR="$ROOT/dist/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$ROOT/.build/arm64-apple-macosx/release/iOSMusicExtractor" "$MACOS_DIR/iOSMusicExtractor"
chmod +x "$MACOS_DIR/iOSMusicExtractor"
cp "$ROOT/AppResources/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$ROOT/AppResources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"

/usr/bin/plutil -replace CFBundleExecutable -string iOSMusicExtractor "$CONTENTS_DIR/Info.plist"
/usr/bin/plutil -replace CFBundleName -string "$APP_NAME" "$CONTENTS_DIR/Info.plist"
/usr/bin/plutil -replace CFBundleDisplayName -string "$APP_NAME" "$CONTENTS_DIR/Info.plist"

printf 'Packaged app bundle: %s\n' "$APP_DIR"
