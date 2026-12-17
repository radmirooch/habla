"""Copy only static assets. Version the shell cache by its content."""
from hashlib import sha256
from pathlib import Path
from shutil import copyfile
from zipfile import ZipFile,ZIP_DEFLATED
from assets import ASSETS,SHELL,DATA,EXTRA

root=Path('.build/mobile')
for name in SHELL:
    copyfile(Path('Web')/name,root/name)
for name in DATA:
    if name!='engine.wasm':
        copyfile(Path('Data')/name,root/name)
for name in EXTRA:
    copyfile(Path('docs/index.html') if name=='roadmap.html' else Path('.build/voices')/name,root/name)
worker=root/'sw.js'
text=worker.read_text()
for name in ASSETS:
    if name not in ['voice.onnx','ort-wasm-simd-threaded.wasm','sw.js','engine.wasm','silero_vad.onnx','en-es-it-pt.tzf']:
        assert "'"+name+"'" in text, 'Missing from the offline shell: '+name
digest=sha256()
for name in ASSETS:
    digest.update(name.encode())
    digest.update((root/name).read_bytes())
assert text.count('habla-shell-3')==1
worker.write_text(text.replace('habla-shell-3','habla-shell-'+digest.hexdigest()[:16]))
out=Path('.build/Habla-Web.zip')
temporary=out.with_suffix('.partial')
with ZipFile(temporary,'w',ZIP_DEFLATED) as package:
    for name in ASSETS:
        package.write(root/name,name)
    for file in [*sorted(Path('Vendor/ASR/src').glob('*.rs')),Path('Vendor/ASR/LICENSE'),
                 *(Path('Tools/web')/name for name in ['memory.rs','build.sh','prepare.py','assets.py','package.py'])]:
        package.write(file,'source/'+str(file))
    package.writestr('source/README.txt','''TinyASR · GPL-3.0-or-later
Upstream and pack notices are in Credits.txt. See Vendor/ASR/LICENSE.
Web changes · 2026-12-14. Memory interface and first refresh timing in Tools/web.
To rebuild engine.wasm, use Rust with the wasm32-unknown-unknown target, Python 3,
and run the commands in Tools/web/build.sh through the rustc invocation from
the source directory. The working tree is generated under .build/asr-web.
The web UI is distributed directly as JS, HTML and CSS.
''')
temporary.replace(out)
print('Built',out, out.stat().st_size, 'bytes')
