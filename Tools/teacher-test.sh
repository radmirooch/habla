#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swiftc -module-cache-path .build/cache -import-objc-header Vendor/ASR/include/tinyasr.h App/{Recognition,MovieAudio,CaptionLayout,Learning,Grammar,Teacher,Store}.swift Tests/TeacherHTTP.swift Lib/aarch64-apple-darwin.a -o .build/teacher-test
python3 Tools/teacher-test.py
