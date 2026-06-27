#!/usr/bin/env bash
# FASE 2 — Notarização do DMG (requer Apple Developer ID).
# Pré-requisitos:
#   1) Certificado "Developer ID Application" no Keychain
#   2) Perfil notarytool salvo:
#        xcrun notarytool store-credentials argo-notary \
#          --apple-id "sergio@argonautas.tv" --team-id "TEAMID" --password "app-specific-pw"
# Uso:
#   SIGN_ID="Developer ID Application: Nome (TEAMID)" NOTARY_PROFILE="argo-notary" bash Packaging/notarize.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PKG="$ROOT/Packaging"
DIST="$ROOT/dist"
APP="$DIST/AudioConverter.app"
VERSION="${VERSION:-1.0}"
DMG="$DIST/AudioConverter-$VERSION.dmg"
: "${SIGN_ID:?defina SIGN_ID=\"Developer ID Application: …\"}"
: "${NOTARY_PROFILE:?defina NOTARY_PROFILE=nome-do-perfil}"

echo "▶︎ Re-assinando .app com Developer ID + entitlements…"
codesign --force --deep --options runtime \
  --entitlements "$PKG/AudioConverter.entitlements" \
  --sign "$SIGN_ID" "$APP"
codesign --verify --strict --verbose=2 "$APP"

echo "▶︎ Reempacotando DMG…"
VERSION="$VERSION" bash "$PKG/make_dmg.sh"

echo "▶︎ Enviando para notarização (pode levar minutos)…"
xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait

echo "▶︎ Grampeando (staple)…"
xcrun stapler staple "$APP"
xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"

echo "✅ Notarizado e grampeado: $DMG"
