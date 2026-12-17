#!/bin/bash
# Kept for old notes: the single app with the voice experiment compiled in.
set -euo pipefail
cd "$(dirname "$0")/.."
VOICE_ENGINE=1 exec bash Tools/mac.sh "${1:-.build/mac-r/Habla.app}"
