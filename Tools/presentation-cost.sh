#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swiftc -O -module-cache-path .build/cache -import-objc-header Vendor/ASR/include/tinyasr.h App/{Recognition,MovieAudio,CaptionLayout,Learning,Grammar,Store}.swift Tests/PresentationCost.swift Lib/aarch64-apple-darwin.a -o .build/presentation-cost
.build/presentation-cost
