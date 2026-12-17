#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
compile() {
 swiftc -module-cache-path .build/cache -import-objc-header Vendor/ASR/include/tinyasr.h App/Recognition.swift Lib/aarch64-apple-darwin.a "$@"
}
compile App/MovieAudio.swift App/CaptionLayout.swift App/Learning.swift App/Grammar.swift App/Teacher.swift App/Store.swift Tests/GrammarChecks.swift Tests/Domain.swift -o .build/domain
.build/domain
compile Tests/Audio.swift -o .build/audio
compile App/MovieAudio.swift App/OverlayPosition.swift Tests/Movie.swift -o .build/movie-test
.build/movie-test
