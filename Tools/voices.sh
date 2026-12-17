#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
source Tools/voice-flags.sh
tmp=$(mktemp -d .build/voices/build.XXXXXX)
out="$tmp/Habla Voices.app/Contents"
mkdir -p "$out/MacOS" "$out/Resources"
swiftc -O -module-cache-path .build/cache -target arm64-apple-macos26.0 -import-objc-header Vendor/ASR/include/tinyasr.h App/*.swift Lib/aarch64-apple-darwin.a "${voiceflags[@]}" -o "$out/MacOS/Habla"
cp Tools/Mac.plist "$out/Info.plist"
plutil -replace CFBundleIdentifier -string local.habla.voices "$out/Info.plist"
plutil -replace CFBundleName -string "Habla Voices" "$out/Info.plist"
plutil -replace CFBundleShortVersionString -string 0.14.0 "$out/Info.plist"
plutil -replace CFBundleVersion -string 29 "$out/Info.plist"
cp Data/* .build/voices/voice.onnx .build/voices/*-LICENSE.txt docs/index.html "$out/Resources"
mv "$out/Resources/index.html" "$out/Resources/roadmap.html"
codesign --force --sign - --identifier local.habla.voices "$tmp/Habla Voices.app"
codesign --verify --strict "$tmp/Habla Voices.app"
echo "$tmp/Habla Voices.app"
