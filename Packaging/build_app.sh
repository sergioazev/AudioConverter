#!/usr/bin/env bash
# Build do AudioConverter.app — Apple Silicon (arm64), assinatura ad-hoc + Hardened Runtime.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PKG="$ROOT/Packaging"
DIST="$ROOT/dist"
APP="$DIST/AudioConverter.app"
APP_NAME="AudioConverter"
ARCHS="${ARCHS:-arm64}"   # exporte ARCHS="arm64 x86_64" para universal

echo "▶︎ Limpando dist/"
rm -rf "$APP"
mkdir -p "$DIST"

echo "▶︎ Build release ($ARCHS)…"
ARCH_FLAGS=""
for a in $ARCHS; do ARCH_FLAGS="$ARCH_FLAGS --arch $a"; done
( cd "$ROOT" && swift build -c release $ARCH_FLAGS )
BIN="$ROOT/.build/release/$APP_NAME"
[ -f "$BIN" ] || BIN="$ROOT/.build/apple/Products/Release/$APP_NAME"

echo "▶︎ Gerando ícone…"
ICONSET="$PKG/AppIcon.iconset"
rm -rf "$ICONSET"; mkdir -p "$ICONSET"
swift "$PKG/gen_icon.swift" "$PKG/icon_1024.png"
for s in 16 32 64 128 256 512 1024; do
  sips -z $s $s "$PKG/icon_1024.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
done
# variantes @2x exigidas pelo iconutil
cp "$ICONSET/icon_32x32.png"   "$ICONSET/icon_16x16@2x.png"
cp "$ICONSET/icon_64x64.png"   "$ICONSET/icon_32x32@2x.png"
cp "$ICONSET/icon_256x256.png" "$ICONSET/icon_128x128@2x.png"
cp "$ICONSET/icon_512x512.png" "$ICONSET/icon_256x256@2x.png"
cp "$ICONSET/icon_1024x1024.png" "$ICONSET/icon_512x512@2x.png"
rm -f "$ICONSET/icon_64x64.png" "$ICONSET/icon_1024x1024.png"
iconutil -c icns "$ICONSET" -o "$PKG/AppIcon.icns"

echo "▶︎ Montando $APP_NAME.app…"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
chmod +x "$APP/Contents/MacOS/$APP_NAME"
cp "$PKG/Info.plist" "$APP/Contents/Info.plist"
cp "$PKG/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

echo "▶︎ Assinando (ad-hoc + hardened runtime)…"
SIGN_ID="${SIGN_ID:--}"   # exporte SIGN_ID="Developer ID Application: …" para release
ENTITLEMENTS_ARG=""
if [ "$SIGN_ID" != "-" ] && [ -f "$PKG/AudioConverter.entitlements" ]; then
  ENTITLEMENTS_ARG="--entitlements $PKG/AudioConverter.entitlements"
fi
codesign --force --deep --options runtime $ENTITLEMENTS_ARG --sign "$SIGN_ID" "$APP"

echo "▶︎ Verificando…"
file "$APP/Contents/MacOS/$APP_NAME"
codesign -dv --verbose=2 "$APP" 2>&1 | sed 's/^/   /'

echo "✅ Pronto: $APP"
