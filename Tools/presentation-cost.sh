#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source Tools/mac-env.sh
swift_asr -O "${core[@]}" Tests/PresentationCost.swift -o "$out/presentation-cost"
"$out/presentation-cost" 
