#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
source Tools/voice-flags.sh
swiftc -D TEST_VOICE -module-cache-path .build/cache -import-objc-header Vendor/ASR/include/tinyasr.h App/{Recognition,Packs,MovieAudio,CaptionLayout,Learning,Grammar,Teacher,Store,Voice}.swift Tests/Voices.swift Lib/aarch64-apple-darwin.a "${voiceflags[@]}" -o .build/voices/check
python3 Tools/web/voice-mix.py
.build/voices/check
