#!/bin/bash
# Offline checks first. With Xcode, also compile unsigned builds for both platforms.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
plutil -lint Habla.xcodeproj/project.pbxproj
swiftc -frontend -parse -target arm64-apple-ios26.0 App/*.swift
python3 - <<'PY'
from pathlib import Path
import json,subprocess
project = json.loads(subprocess.check_output(["plutil","-convert","json","-o","-","Habla.xcodeproj/project.pbxproj"]))
objects = project['objects']
target = next(x for x in objects.values() if x.get('isa')=='PBXNativeTarget' and x['name']=='Habla')
for phase, expected in [('PBXSourcesBuildPhase',set(Path('App').glob('*.swift'))),
                        ('PBXResourcesBuildPhase',{p for p in Path('Data').iterdir() if p.suffix!='.icns' and not p.name.startswith('.') and p.name!='mt'} | {Path('Assets.xcassets')})]:
    group = next(objects[k] for k in target['buildPhases'] if objects[k]['isa']==phase)
    files = [Path(objects[objects[k]['fileRef']]['path']) for k in group['files']]
    assert set(files)==expected and len(files)==len(expected) and all(p.exists() for p in files), phase
    if phase=='PBXSourcesBuildPhase': assert Path('App/Main.swift') in files
    print('PASS',phase,len(files))
for k in objects[target['buildConfigurationList']]['buildConfigurations']:
    cfg=objects[k]['buildSettings']
    assert Path(cfg['SWIFT_OBJC_BRIDGING_HEADER']).is_file()
    for sdk,suffix in [('iphoneos',''),('iphonesimulator','-sim')]:
        lib='Lib/aarch64-apple-ios'+suffix+'.a'
        assert '$(SRCROOT)/'+lib in cfg['OTHER_LDFLAGS[sdk='+sdk+'*]']
        assert 'arm64' in subprocess.check_output(['lipo','-archs',lib],text=True)
manifest = json.loads(Path('Data/packs.json').read_text())
for item in manifest['models'] + manifest['dictionaries'] + manifest['dialects']:
    assert (Path('Data')/item['file']).stat().st_size>0, item['file']
print('PASS · arm64 libraries, model resources and bridging header')
PY
if ! xcrun --sdk iphoneos --show-sdk-path >/dev/null 2>&1; then
    echo "BLOCKED · iPhoneOS SDK unavailable. No iOS binary built." >&2
    exit 2
fi
for sdk in iphoneos iphonesimulator; do
    xcodebuild -project Habla.xcodeproj -scheme Habla -configuration Debug -sdk "$sdk" \
        -derivedDataPath "$PWD/.build/mac-r/ios-$sdk" ARCHS=arm64 ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build
done
