#!/bin/bash
# Tests, build and verify a candidate in .build/mac-r without touching Habla.app in the root.
set -euo pipefail
cd "$(dirname "$0")/.."
source VERSION
source Tools/mac-env.sh
plutil -lint Habla.xcodeproj/project.pbxproj
grep -Fq "\"MARKETING_VERSION\" = \"$HABLA_VERSION\"" Habla.xcodeproj/project.pbxproj
grep -Fq "\"CURRENT_PROJECT_VERSION\" = \"$HABLA_BUILD\"" Habla.xcodeproj/project.pbxproj
dir=$(mktemp -d "$out/check-$HABLA_VERSION-$HABLA_BUILD.XXXXXX")
bash Tools/test.sh | tee "$dir/tests.log"
bash Tools/mac.sh "$dir/Habla.app"
codesign --verify --strict "$dir/Habla.app"
if diff -qr Data "$dir/Habla.app/Contents/Resources" | grep -v -E 'Only in .*Resources: (voice.onnx|.*-LICENSE.txt)$'; then exit 1; fi
test "$(plutil -extract CFBundleShortVersionString raw "$dir/Habla.app/Contents/Info.plist")" = "$HABLA_VERSION"
printf 'Verified %s (%s) in %s\n' "$HABLA_VERSION" "$HABLA_BUILD" "$dir/Habla.app"
