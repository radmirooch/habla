#!/bin/bash
# Floating panel and views without the app entry point, with an in-memory session.
# Needs a graphical session. Snapshots go to .build/mac-r.
set -euo pipefail
cd "$(dirname "$0")/.."
source Tools/mac-env.sh
swift_asr -target arm64-apple-macos26.0 $(ls App/*.swift | grep -v '^App/Main.swift$' | grep -v -E 'App/(Voice|VoiceViews)\.swift') Tests/Panel.swift -o "$out/test-overlay"
if [[ "${1:-}" == "--build-only" ]]; then exit 0; fi
HABLA_OUT="$out" "$out/test-overlay" | grep "PASS · floating panel"
