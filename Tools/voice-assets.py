"""Fetch verified artifacts for private testing. No data is uploaded."""
import subprocess,hashlib,json,tarfile,sys
from pathlib import Path
root=Path('.build/voices')
root.mkdir(exist_ok=True,parents=True)
for name,meta in json.loads(Path('Tools/voice-assets.json').read_text()).items():
    file=root/name
    if not file.exists() and '--offline' not in sys.argv:
        subprocess.run(['curl','-fsSL','--retry','2',meta['url'],'-o',file],check=True)
    if hashlib.sha256(file.read_bytes()).hexdigest()!=meta['sha256']:raise ValueError(name)
for name in ['web.tgz','runtime.tar.bz2']:
    with tarfile.open(root/name) as t:
        for entry in t:
            if not entry.isfile(): continue
            path=Path(entry.name)
            if name=='web.tgz':
                if path.name not in ['ort.wasm.min.js','ort-wasm-simd-threaded.mjs','ort-wasm-simd-threaded.wasm']:continue
                path=Path(path.name)
            elif path.suffix!='.a':continue
            if path.is_absolute() or '..' in path.parts:raise ValueError(path)
            f=root/path
            f.parent.mkdir(exist_ok=True,parents=True)
            data=t.extractfile(entry).read()
            if not f.exists() or f.read_bytes()!=data:f.write_bytes(data)
folder=root/'import'
folder.mkdir(exist_ok=True)
(folder/'module.modulemap').write_text('module Voices { header "c-api.h" export * }\n')
(folder/'c-api.h').write_bytes((root/'c-api.h').read_bytes())
print('PASS · checked static libraries, runtime, model, headers and licenses')
