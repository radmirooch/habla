#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
swiftc -module-cache-path .build/cache -import-objc-header Vendor/ASR/include/tinyasr.h App/{Recognition,MovieAudio,CaptionLayout,Learning,Grammar,Teacher,Store}.swift Tests/{GrammarChecks,Domain}.swift Lib/aarch64-apple-darwin.a -o .build/study-transfer
.build/study-transfer > .build/transfer-native.log
node Tools/web/transfer-test.mjs
HABLA_WEB_TEST_PACK=.build/phone-transfer.json .build/study-transfer > .build/transfer-web.log
grep 'web → native' .build/transfer-web.log
