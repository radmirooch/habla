#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
app="${1:-Habla.app}"
out="$app/Contents"
mkdir -p "$out"/{MacOS,Resources}
swiftc -module-cache-path .build/cache -O -target arm64-apple-macos26.0 -import-objc-header Vendor/ASR/include/tinyasr.h App/*.swift Lib/aarch64-apple-darwin.a -o "$out/MacOS/Habla"
cp Tools/Mac.plist "$out/Info.plist"
cp Data/* "$out/Resources/"
codesign --force --sign - --identifier local.habla.dialog "$app"
codesign --verify --strict "$app"
