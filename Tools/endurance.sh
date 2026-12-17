#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swiftc -module-cache-path .build/cache -import-objc-header Vendor/ASR/include/tinyasr.h App/{Recognition,MovieAudio,CaptionLayout,Learning,Grammar,Store}.swift Tests/Endurance.swift Lib/aarch64-apple-darwin.a -o .build/endurance
.build/endurance "${1:-5}"
