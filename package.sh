#!/bin/sh
# Builds Vinyl.app and packages it as a distributable zip:
#   ./package.sh            # builds, then writes Vinyl-<version>-macOS.zip here
# The version comes from CFBundleShortVersionString in Resources/Info.plist.
set -e
cd "$(dirname "$0")"

./build.sh

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
ZIP="Vinyl-${VERSION}-macOS.zip"
rm -f "$ZIP" "$ZIP.sha256"
ditto -c -k --sequesterRsrc --keepParent Vinyl.app "$ZIP"
shasum -a 256 "$ZIP" | tee "$ZIP.sha256"
echo "Packaged $PWD/$ZIP"
