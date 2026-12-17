#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source Tools/mac-env.sh
export HABLA_OUT="$out" HABLA_TRANSFER_OUT="$out/phone-transfer.json"
swift_asr "${core[@]}" Tests/{GrammarChecks,Storage,Domain}.swift -o "$out/study-transfer"
"$out/study-transfer" > "$out/transfer-native.log"
node Tools/web/transfer-test.mjs
HABLA_WEB_TEST_PACK="$HABLA_TRANSFER_OUT" "$out/study-transfer" > "$out/transfer-web.log"
grep 'web → native' "$out/transfer-web.log"
