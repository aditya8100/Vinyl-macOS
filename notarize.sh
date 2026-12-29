#!/bin/sh
# Notarizes Vinyl.app with Apple and staples the ticket, then re-zips.
# Run after package.sh. Needs Apple credentials in the environment:
#   NOTARY_KEY_ID, NOTARY_ISSUER_ID, NOTARY_TEAM_ID, NOTARY_KEY_P8 (path).
set -e
cd "$(dirname "$0")"
: "${NOTARY_KEY_ID:?set NOTARY_KEY_ID}"
: "${NOTARY_ISSUER_ID:?set NOTARY_ISSUER_ID}"
: "${NOTARY_TEAM_ID:?set NOTARY_TEAM_ID}"
: "${NOTARY_KEY_P8:?set NOTARY_KEY_P8}"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
ZIP="Vinyl-${VERSION}-macOS.zip"
echo "Submitting $ZIP to Apple's notary..."
submit_attempt=1
until xcrun notarytool submit "$ZIP" --key "$NOTARY_KEY_P8" --key-id "$NOTARY_KEY_ID" \
    --issuer "$NOTARY_ISSUER_ID" --team-id "$NOTARY_TEAM_ID" --wait; do
  submit_attempt=$((submit_attempt + 1))
  if [ "$submit_attempt" -gt 3 ]; then
    echo "Notarization submission failed 3 times; giving up."
    exit 1
  fi
  echo "Submission failed; retrying ($submit_attempt/3) in 30s..."
  sleep 30
done
echo "Stapling the ticket..."
xcrun stapler staple Vinyl.app
rm -f "$ZIP" "$ZIP.sha256"
ditto -c -k --sequesterRsrc --keepParent Vinyl.app "$ZIP"
shasum -a 256 "$ZIP" | tee "$ZIP.sha256"
echo "Notarized and repackaged $PWD/$ZIP"
