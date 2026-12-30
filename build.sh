#!/bin/sh
# Builds Vinyl.app with the Command Line Tools alone — no Xcode project.
#
# Signing is optional. An ad-hoc build runs fine, with one annoyance: macOS
# ties the Automation grant for Spotify and Apple Music to the exact build,
# so it asks again after every rebuild. A self-signed certificate named
# "Vinyl Local" in your keychain fixes that, and this script picks it up
# automatically. See the README for how to make one.
#
#   ./build.sh            build Vinyl.app here
#   ./build.sh --run      build, then launch it
#   VINYL_SIGNING_IDENTITY=<sha1-or-name> ./build.sh
set -e
cd "$(dirname "$0")"

APP="Vinyl.app"
MACOS="$APP/Contents/MacOS"
RES="$APP/Contents/Resources"
FRAMEWORKS="$APP/Contents/Frameworks"
mkdir -p "$MACOS" "$RES" "$FRAMEWORKS"

# Sparkle is the one dependency: in-app updates. Pinned and hashed, fetched
# once into Vendor/ (gitignored) so repeat builds work fully offline.
SPARKLE_VERSION="2.11.1"
SPARKLE_SHA="d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98"
SPARKLE_DIR="Vendor/sparkle"
if [ ! -d "$SPARKLE_DIR/Sparkle.framework" ]; then
    echo "Fetching Sparkle $SPARKLE_VERSION..."
    mkdir -p Vendor
    curl -fsSL -o Vendor/sparkle.tar.xz \
        "https://github.com/sparkle-project/Sparkle/releases/download/$SPARKLE_VERSION/Sparkle-$SPARKLE_VERSION.tar.xz"
    echo "$SPARKLE_SHA  Vendor/sparkle.tar.xz" | shasum -a 256 -c -
    mkdir -p "$SPARKLE_DIR"
    tar -xf Vendor/sparkle.tar.xz -C "$SPARKLE_DIR"
    rm Vendor/sparkle.tar.xz
fi

# Build for the machine in front of us, so an Intel Mac works too.
ARCH="$(uname -m)"
echo "Compiling for $ARCH..."
swiftc -O -swift-version 5 \
    -target "$ARCH-apple-macosx14.0" \
    -framework AppKit -framework CoreImage -framework ServiceManagement \
    -F "$SPARKLE_DIR" -framework Sparkle \
    -Xlinker -rpath -Xlinker "@executable_path/../Frameworks" \
    Sources/*.swift -o "$MACOS/Vinyl"

rm -rf "$FRAMEWORKS/Sparkle.framework"
cp -R "$SPARKLE_DIR/Sparkle.framework" "$FRAMEWORKS/"

cp Resources/Info.plist "$APP/Contents/Info.plist"

# The icon is committed under Resources/ so a fresh checkout (and CI) never
# needs the Swift interpreter to build. When Icon.swift changes, the icon is
# redrawn and the committed copies refreshed — commit those with your change.
if [ ! -f Resources/Vinyl.icns ] || [ Resources/Vinyl.icns -ot Sources/Icon.swift ]; then
    echo "Drawing the icon..."
    TMP="$(mktemp -d)"
    Tools/run.sh Sources/main.swift --icon "$TMP/icon.png"
    mkdir -p "$TMP/Vinyl.iconset"
    for size in 16 32 128 256 512; do
        sips -z $size $size "$TMP/icon.png" --out "$TMP/Vinyl.iconset/icon_${size}x${size}.png" >/dev/null
        double=$((size * 2))
        sips -z $double $double "$TMP/icon.png" --out "$TMP/Vinyl.iconset/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$TMP/Vinyl.iconset" -o "$RES/Vinyl.icns"
    cp "$TMP/icon.png" "$RES/icon.png"
    cp "$RES/Vinyl.icns" Resources/Vinyl.icns
    cp "$RES/icon.png" Resources/icon.png
else
    cp Resources/Vinyl.icns "$RES/Vinyl.icns"
    cp Resources/icon.png "$RES/icon.png"
fi

IDENTITY="${VINYL_SIGNING_IDENTITY:-}"
if [ -z "$IDENTITY" ] && security find-identity -v -p codesigning 2>/dev/null | grep -q "Vinyl Local"; then
    IDENTITY="Vinyl Local"
fi

# Nested code signs inside-out with the same identity: Sparkle's helpers,
# then the framework, then the app itself below.
NESTED_IDENTITY="${IDENTITY:--}"
if echo "$IDENTITY" | grep -q "Developer ID"; then
    NESTED_FLAGS="--options runtime --timestamp"
else
    NESTED_FLAGS=""
fi
find "$FRAMEWORKS" -name "*.xpc" -exec codesign --force --sign "$NESTED_IDENTITY" $NESTED_FLAGS {} \;
codesign --force --sign "$NESTED_IDENTITY" $NESTED_FLAGS "$FRAMEWORKS/Sparkle.framework/Versions/B/Autoupdate"
codesign --force --sign "$NESTED_IDENTITY" $NESTED_FLAGS "$FRAMEWORKS/Sparkle.framework/Versions/B/Updater.app"
codesign --force --sign "$NESTED_IDENTITY" $NESTED_FLAGS "$FRAMEWORKS/Sparkle.framework"

if [ -n "$IDENTITY" ]; then
    echo "Signing with '$IDENTITY'…"
    if echo "$IDENTITY" | grep -q "Developer ID"; then
        # Distribution: hardened runtime plus a timestamp, or Apple won't notarize it.
        # The entitlement travels with it: without automation.apple-events the
        # hardened runtime refuses every Apple Event with -1743 and no prompt.
        codesign --force --sign "$IDENTITY" --identifier com.vinyl.desktop \
            --options runtime --timestamp --entitlements Resources/Vinyl.entitlements "$APP"
    else
        codesign --force --sign "$IDENTITY" --identifier com.vinyl.desktop "$APP"
    fi
else
    echo "Ad-hoc signing. Make a 'Vinyl Local' certificate (see the README) if"
    echo "you don't want to re-approve Automation access after every rebuild."
    codesign --force --sign - --identifier com.vinyl.desktop "$APP"
fi

codesign --verify --deep --strict "$APP" && echo "Signature verifies."
echo "Built $PWD/$APP"

if [ "$1" = "--run" ]; then
    pkill -x Vinyl 2>/dev/null || true
    sleep 1
    open "$APP"
fi
