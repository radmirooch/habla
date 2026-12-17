#!/bin/bash
# Build and verify an isolated macOS candidate without replacing or opening Habla.app.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(plutil -extract CFBundleShortVersionString raw Tools/Mac.plist)
build=$(plutil -extract CFBundleVersion raw Tools/Mac.plist)
[[ $version =~ ^[0-9]+([.][0-9]+)*$ && $build =~ ^[0-9]+$ ]]
mkdir -p .build
candidate_dir=$(mktemp -d ".build/check-$version-$build.XXXXXX")
candidate="$candidate_dir/Habla.bundle"
live="Habla.app/Contents/MacOS/Habla"
if [[ -f $live ]]; then
    shasum -a 256 "$live" > "$candidate_dir/installed.sha256"
fi
plutil -lint Habla.xcodeproj/project.pbxproj
grep -Fq "\"MARKETING_VERSION\" = \"$version\"" Habla.xcodeproj/project.pbxproj
grep -Fq "\"CURRENT_PROJECT_VERSION\" = \"$build\"" Habla.xcodeproj/project.pbxproj
bash Tools/test.sh | tee "$candidate_dir/tests.log"
bash Tools/mac.sh "$candidate"
codesign --verify --strict "$candidate"
diff -qr Data "$candidate/Contents/Resources"
if [[ -f "$candidate_dir/installed.sha256" ]]; then
    shasum -a 256 -c "$candidate_dir/installed.sha256"
fi
printf 'Verified %s (%s) in %s\n' "$version" "$build" "$candidate"
