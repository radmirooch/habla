#!/bin/bash
# Build the macOS app: bash Tools/mac.sh [path/Habla.app]
# Version and build number come from VERSION. Resources come from Data/.
# VOICE_ENGINE=auto (default) adds the voice experiment when the local voice
# libraries from Tools/voice-assets.py exist, 1 requires them, 0 leaves them out.
set -euo pipefail
cd "$(dirname "$0")/.."
source VERSION
[[ ${HABLA_VERSION:-} =~ ^[0-9]+([.][0-9]+)*$ && ${HABLA_BUILD:-} =~ ^[0-9]+$ ]] || { echo "VERSION is malformed" >&2; exit 2; }
app="${1:-.build/mac-r/Habla.app}"
case "$app" in */Habla.app|Habla.app|*.bundle) ;; *) echo "Output must be …/Habla.app or a .bundle" >&2; exit 2;; esac
[[ -f Data/packs.json ]] || echo "warning: Data/packs.json missing, the app falls back to Spanish only" >&2
cache="${HABLA_CACHE:-.build/mac-r/cache}"
mode="${VOICE_ENGINE:-auto}"
source Tools/voice-flags.sh
extra=()
voice=0
if [[ $mode != 0 ]]; then
    if [[ -d $lib && -f $voices/voice.onnx && -d $voices/import ]]; then
        extra=("${voiceflags[@]}")
        voice=1
    elif [[ $mode == 1 ]]; then
        echo "VOICE_ENGINE=1 needs $voices from Tools/voice-assets.py --offline" >&2
        exit 2
    fi
fi
out="$app/Contents"
rm -rf "$app"
mkdir -p "$out/MacOS" "$out/Resources" "$cache"
swiftc -O -module-cache-path "$cache" -target arm64-apple-macos26.0 -import-objc-header Vendor/ASR/include/tinyasr.h \
    App/*.swift Lib/aarch64-apple-darwin.a ${extra[@]+"${extra[@]}"} -o "$out/MacOS/Habla"
cp Tools/Mac.plist "$out/Info.plist"
plutil -replace CFBundleShortVersionString -string "$HABLA_VERSION" "$out/Info.plist"
plutil -replace CFBundleVersion -string "$HABLA_BUILD" "$out/Info.plist"
cp -R Data/. "$out/Resources/"
# The local translator also works when Apple language packs are absent.
cp Web/translator.js NOTICE.md "$out/Resources/"
python3 Tools/packs.py --check
if [[ $voice == 1 ]]; then
    cp "$voices/voice.onnx" "$voices"/*-LICENSE.txt "$out/Resources/"
fi
codesign --force --sign - --identifier local.habla.dialog "$app"
codesign --verify --strict "$app"
echo "Built $app · $HABLA_VERSION ($HABLA_BUILD) · voice $voice"
