#!/bin/bash
# Fast checks without microphone, network or the owner's data. Outputs go to .build/mac-r.
set -euo pipefail
cd "$(dirname "$0")/.."
source Tools/mac-env.sh
export HABLA_OUT="$out"
swift_asr "${core[@]}" Tests/GrammarChecks.swift Tests/Storage.swift Tests/Domain.swift -o "$out/domain"
"$out/domain"
swift_asr "${core[@]}" Tests/Audio.swift -o "$out/audio"
swift_asr "${core[@]}" App/OverlayPosition.swift Tests/Movie.swift -o "$out/movie-test"
"$out/movie-test"
