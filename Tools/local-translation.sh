#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source Tools/mac-env.sh
swift_asr "${core[@]}" Tests/LocalTranslation.swift -o "$out/local-translation"
if [[ "${1:-}" != "--build-only" ]]; then "$out/local-translation" "${1:-1}"; fi
