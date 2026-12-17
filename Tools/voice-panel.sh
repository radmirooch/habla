#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
source Tools/voice-flags.sh
sed '/^@main struct Habla/,$d' App/Habla.swift > .build/voices/Home.swift
sed 's/DictionaryES(directory: Bundle.main.resourceURL!)/DictionaryES(directory:URL(fileURLWithPath:"Data"))/' App/Store.swift > .build/voices/Store.swift
swiftc -D TEST_VOICE -module-cache-path .build/cache -target arm64-apple-macos26.0 -import-objc-header Vendor/ASR/include/tinyasr.h $(find App -name '*.swift' ! -name 'Habla.swift' ! -name 'Store.swift') .build/voices/{Home,Store}.swift Tests/VoicePanel.swift Lib/aarch64-apple-darwin.a "${voiceflags[@]}" -o .build/voices/visual
