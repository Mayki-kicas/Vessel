#!/usr/bin/env bash
# Construit un DMG distribuable de ContainerUI.
#
# Signature ad-hoc par défaut (fonctionne en local). Pour une distribution
# large, exporte DEVELOPER_ID pour signer, puis notarise (voir la fin).
#
# Usage : ./scripts/dmg.sh
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="Vessel"
VERSION="0.1.0"
APP_DIR="build/${APP_NAME}.app"
DMG="build/${APP_NAME}-${VERSION}.dmg"
STAGE="build/dmg-stage"

# 1) Construit le bundle .app à jour.
./scripts/bundle.sh

# 2) Signe avec un Developer ID si fourni, sinon ad-hoc (déjà fait par bundle.sh).
if [[ -n "${DEVELOPER_ID:-}" ]]; then
    echo "▸ Signature avec '${DEVELOPER_ID}'…"
    codesign --force --deep --options runtime \
        --sign "${DEVELOPER_ID}" "${APP_DIR}"
fi

# 3) Prépare la mise en scène : l'app + un lien vers /Applications.
echo "▸ Préparation du DMG…"
rm -rf "${STAGE}" "${DMG}"
mkdir -p "${STAGE}"
cp -R "${APP_DIR}" "${STAGE}/"
ln -s /Applications "${STAGE}/Applications"

# 4) Crée le DMG compressé.
hdiutil create \
    -volname "${APP_NAME}" \
    -srcfolder "${STAGE}" \
    -ov -format UDZO \
    "${DMG}" >/dev/null

rm -rf "${STAGE}"
echo "✓ DMG prêt : ${DMG}"

cat <<'NOTE'

Pour une distribution hors de ta machine :
  1. Signer avec un Developer ID Application :
       DEVELOPER_ID="Developer ID Application: Ton Nom (TEAMID)" ./scripts/dmg.sh
  2. Notariser le DMG :
       xcrun notarytool submit build/Vessel-0.1.0.dmg \
         --apple-id <email> --team-id <TEAMID> --password <app-specific-pw> --wait
  3. Agrafer le ticket :
       xcrun stapler staple build/Vessel-0.1.0.dmg
NOTE
