#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swiftc -module-cache-path .build/cache -import-objc-header Vendor/ASR/include/tinyasr.h App/{Recognition,MovieAudio,CaptionLayout,Learning,Grammar,Store}.swift Tests/LocalTranslation.swift Lib/aarch64-apple-darwin.a -o .build/local-translation
if [[ "${1:-}" != "--build-only" ]]; then .build/local-translation "${1:-1}"; fi
