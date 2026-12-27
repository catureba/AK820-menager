#!/bin/sh
# Compila, assina, notariza e publica o app. Uso: sh release.sh v0.3.1
# Preparação (uma vez):
#   xcrun notarytool store-credentials notary --apple-id SEU_APPLE_ID --team-id SEU_TEAM_ID
#   gh auth login
set -e
cd "$(dirname "$0")"
TAG="${1:?informe a versão, por exemplo v0.3.1}"
APP="build/AK820 Control.app"
ZIP="build/AK820-Control-mac.zip"

SIGN_IDENTITY="${SIGN_IDENTITY:-Developer ID Application}" sh build.sh

ditto -c -k --keepParent "$APP" "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile notary --wait
xcrun stapler staple "$APP"          # falha se a Apple tiver recusado
spctl --assess --type execute -v "$APP"
rm "$ZIP"; ditto -c -k --keepParent "$APP" "$ZIP"   # zip com o selo da Apple

if gh release view "$TAG" >/dev/null 2>&1; then
  gh release upload "$TAG" "$ZIP" --clobber
else
  gh release create "$TAG" "$ZIP" --title "AK820 Control $TAG" --notes-file .github/notas-release.md
fi
