#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source Tools/mac-env.sh
swift_asr "${core[@]}" Tests/Endurance.swift -o "$out/endurance"
"$out/endurance" "${1:-5}"
