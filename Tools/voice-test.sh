#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
source Tools/mac-env.sh
source Tools/voice-flags.sh
swiftc -D TEST_VOICE -module-cache-path "$cache" -import-objc-header Vendor/ASR/include/tinyasr.h App/{Recognition,Packs,MovieAudio,CaptionLayout,Learning,Grammar,Teacher,Store,Voice}.swift Tests/Voices.swift Lib/aarch64-apple-darwin.a "${voiceflags[@]}" -o "$out/voice-check"
mkdir -p "$out/mix/.build/voices"
if [[ ! -e "$out/mix/.build/reading" ]]; then
    ln -s "$PWD/.build/reading" "$out/mix/.build/reading"
fi
script="$PWD/Tools/web/voice-mix.py"
(cd "$out/mix" && python3 "$script")
HABLA_OUT="$out" "$out/voice-check"
