#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source Tools/mac-env.sh
swift_asr "${core[@]}" Tests/TeacherHTTP.swift -o "$out/teacher-test"
HABLA_OUT="$out" python3 Tools/teacher-test.py
