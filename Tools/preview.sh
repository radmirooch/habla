#!/bin/bash
# A separate private app inside the ZIP. The folder on disk remains a .bundle
# and is never opened or registered during tests.
set -euo pipefail
cd "$(dirname "$0")/.."
dir=$(mktemp -d .build/preview.XXXXXX)
bash Tools/candidate.sh | tee "$dir/release.log"
candidate=$(awk '/^Verified .* in \.build\/check-/ {print $NF}' "$dir/release.log")
[[ "$candidate" == .build/check-*/Habla.bundle ]]
bundle="$dir/Habla.bundle"
cp -R "$candidate" "$bundle"
plutil -replace CFBundleIdentifier -string local.habla.preview "$bundle/Contents/Info.plist"
plutil -replace CFBundleName -string "Habla Preview" "$bundle/Contents/Info.plist"
codesign --force --sign - --identifier local.habla.preview "$bundle"
codesign --verify --strict "$bundle"
python3 - "$dir" <<'PY'
from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
import sys
folder=Path(sys.argv[1])
root=folder/'Habla.bundle'
archive=folder/'Habla-Mac-Preview.zip'
check=folder/'verify.bundle'
with ZipFile(archive,'w',ZIP_DEFLATED) as z:
    for f in sorted(root.rglob('*')):
        if f.is_file():
            z.write(f,'Habla Preview.app/'+str(f.relative_to(root)))
with ZipFile(archive) as z:
    assert z.testzip() is None
    for info in z.infolist():
        f=check/Path(info.filename).relative_to('Habla Preview.app')
        f.parent.mkdir(parents=True,exist_ok=True)
        f.write_bytes(z.read(info))
        f.chmod((info.external_attr >> 16)&0o777)
PY
codesign --verify --strict "$dir/verify.bundle"
test "$(plutil -extract CFBundleIdentifier raw "$dir/verify.bundle/Contents/Info.plist")" = local.habla.preview
diff -qr Data "$dir/verify.bundle/Contents/Resources"
shasum -c .build/installed090.sha
cp "$dir/Habla-Mac-Preview.zip" .build/Habla-Mac-Preview.zip
echo "Verified .build/Habla-Mac-Preview.zip from $bundle"
