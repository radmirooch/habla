#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - <<'PY'
s=open('App/Store.swift').read().replace('FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent(HistoryLocation.relativePath(for:Bundle.main.bundleIdentifier))','FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "/Empty.json")')
assert 'applicationSupportDirectory' not in s, 'Panel test must not open real history'
s=s.replace('DictionaryES(directory: Bundle.main.resourceURL!)','DictionaryES(directory:URL(fileURLWithPath:"Data"))')
a=s.index('        do {',s.index('    init() {',s.index('class Session:')))
b=s.index('    func refresh()',a)
s=s[:a]+'''        glossary = Glossary(dictionary,archive.words)
        UserDefaults.standard.set("По словам",forKey:"readingMode")
    }
    func save() {}
'''+s[b:]
open('.build/PreviewStore.swift','w').write(s)
PY
sed '/^@main struct Habla/,$d' App/Habla.swift > .build/PreviewHome.swift
swiftc -module-cache-path .build/cache -target arm64-apple-macos26.0 -import-objc-header Vendor/ASR/include/tinyasr.h App/{Interface,Subtitles,Recognition,Learning,Grammar,GrammarViews,Teacher,TeacherViews,Study,CaptionLayout,Cinema,MoviePages,CinemaViews,MovieAudio,OverlayPosition}.swift .build/Preview{Store,Home}.swift Tests/Panel.swift Lib/aarch64-apple-darwin.a -o .build/test-overlay
if [[ "${1:-}" == "--build-only" ]]; then exit 0; fi
.build/test-overlay | grep "PASS · floating panel"
