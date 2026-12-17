#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source Tools/mac-env.sh
swift_asr "${core[@]}" Tests/Pacing.swift -o "$out/pacing"
"$out/pacing" "${1:-2}"
