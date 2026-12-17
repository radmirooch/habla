#!/bin/bash
# Voice experiment views with an in-memory session. Reads voice libraries from .build/voices,
# writes only to .build/mac-r. Run the binary in a graphical session.
set -euo pipefail
cd "$(dirname "$0")/.."
source Tools/mac-env.sh
source Tools/voice-flags.sh
swift_asr -D TEST_VOICE -target arm64-apple-macos26.0 $(ls App/*.swift | grep -v '^App/Main.swift$') Tests/VoicePanel.swift "${voiceflags[@]}" -o "$out/voice-visual"
echo "$out/voice-visual"
