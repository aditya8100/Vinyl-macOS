#!/bin/sh
# Dev harness: run the app sources through the Swift interpreter, which is how
# scene work gets iterated on before there's a signed bundle to launch.
#   Tools/run.sh Tools/sheet/main.swift /tmp/sheet.png
# The last argument list passes through; sources are concatenated because
# `swift` only executes one file.
set -e
cd "$(dirname "$0")/.."
ENTRY="$1"; shift
TMP="$(mktemp -t vinyl-dev).swift"
# Every source except the app entry point, then the chosen entry point.
for f in Sources/*.swift; do
  [ "$f" = "Sources/main.swift" ] || cat "$f"
done > "$TMP"
cat "$ENTRY" >> "$TMP"
if [ ! -d Vendor/sparkle/Sparkle.framework ]; then
  echo "Vendor/sparkle is missing — run ./build.sh once to fetch Sparkle." >&2
  exit 1
fi
exec swift -O -swift-version 5 -F "$PWD/Vendor/sparkle" -framework Sparkle \
  -Xlinker -rpath -Xlinker "$PWD/Vendor/sparkle" "$TMP" "$@"
