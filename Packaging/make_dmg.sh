#!/usr/bin/env bash
# Empacota AudioConverter.app num .dmg de instalação (drag-to-Applications).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
APP="$DIST/AudioConverter.app"
VERSION="${VERSION:-1.0}"
DMG="$DIST/AudioConverter-$VERSION.dmg"
STAGE="$DIST/dmg_stage"

[ -d "$APP" ] || { echo "✗ $APP não existe. Rode build_app.sh primeiro."; exit 1; }

echo "▶︎ Preparando staging…"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

echo "▶︎ Criando DMG…"
hdiutil create -volname "Audio Converter" \
  -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null

rm -rf "$STAGE"
echo "✅ DMG: $DMG"
