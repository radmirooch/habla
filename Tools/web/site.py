"""Build the static Habla site (GitHub Pages ready). Nothing is published.

python3 Tools/web/site.py                       # dist/site
python3 Tools/web/site.py --out .build/web-r/site --zip .build/web-r/Habla-Web.zip

Layout: shell at the root, packs/ (packs.json, models, dictionaries),
prompts/, build.json (version, engine hash), source/ (GPL), .nojekyll.
"""
import argparse, json, shutil, sys
from base64 import b64encode
from hashlib import sha256
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
sys.path.insert(0,str(Path(__file__).resolve().parent))
from assets import SHELL, NOTICES, VOICE, VOICE_ON_DEMAND, SOURCE_TOOLS

ROOT=Path(__file__).resolve().parents[2]
parser=argparse.ArgumentParser()
parser.add_argument('--out',default='dist/site')
parser.add_argument('--zip',help='Also write a zip of the site')
parser.add_argument('--engine',help='engine.wasm (default: .build/web-r/engine.wasm, then .build/mobile/engine.wasm)')
parser.add_argument('--manifest',default='Data/packs.json')
parser.add_argument('--bundle',default='es-ru',help='Dictionary ids kept in the offline shell (comma separated)')
parser.add_argument('--no-voice',action='store_true',help='Leave out the voice experiment files')
args=parser.parse_args()

def digest(path):
    h=sha256()
    with open(path,'rb') as f:
        for block in iter(lambda:f.read(1<<20),b''): h.update(block)
    return h.hexdigest()
def version():
    values=dict(line.split('=',1) for line in (ROOT/'VERSION').read_text().split() if '=' in line)
    return values['HABLA_VERSION'],int(values['HABLA_BUILD'])

final=(ROOT/args.out).resolve()
if final==ROOT or ROOT not in final.parents: sys.exit('Output must be inside the project')
# Build next to the target and swap at the end: a failed build keeps the old site.
out=final.with_name(final.name+'.partial')
if out.exists(): shutil.rmtree(out)
out.mkdir(parents=True)
files=[]
def put(source,name):
    target=out/name
    target.parent.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(source,target)
    files.append(name)

reader=['Books/'+p.name for p in sorted((ROOT/'Data/Books').iterdir()) if p.suffix in ('.js','.css') and p.name!='mac.js']
for name in reader: put(ROOT/'Data'/name,name)
for p in sorted((ROOT/'Data/Books').glob('*.txt')): put(p,'Books/'+p.name)
for name in SHELL: put(ROOT/'Web'/name,name)
for name in NOTICES: put(ROOT/'Data'/name,name)
engine=Path(args.engine) if args.engine else next((p for p in (ROOT/'.build/web-r/engine.wasm',ROOT/'.build/mobile/engine.wasm') if p.exists()),None)
if not engine or not engine.exists(): sys.exit('engine.wasm not found. Run Tools/web/build.sh first.')
put(engine,'engine.wasm')
voice=[]
if not args.no_voice:
    for name in VOICE:
        source=ROOT/'.build/voices'/name
        if source.exists(): put(source,name);voice.append(name)
    if len(voice)!=len(VOICE): print('Voice experiment files incomplete, experiment will report it:',sorted(set(VOICE)-set(voice)))

# Packs. Names, sizes and hashes come from the manifest; the files must match.
manifest_path=ROOT/args.manifest
if not manifest_path.exists(): sys.exit(f'{args.manifest} not found. Run Tools/packs.py.')
manifest=json.loads(manifest_path.read_text())
assert manifest.get('schema')==1, 'Unknown packs.json schema'
def pack(item,source_root=ROOT/'Data'):
    source=source_root/item['file']
    if not source.exists(): sys.exit(f'Missing pack file {source}')
    if source.stat().st_size!=item['bytes'] or digest(source)!=item['sha256']:
        sys.exit(f'{source} does not match packs.json (bytes or sha256). Run Tools/packs.py.')
    put(source,'packs/'+item['file'])
for m in manifest['models']: pack(m)
for d in manifest.get('dictionaries',[])+manifest.get('dialects',[]): pack(d)
for part in manifest.get('translator',{}).get('parts',{}).values():
    for f in part: pack(f)
(out/'packs').mkdir(exist_ok=True)
put(manifest_path,'packs/packs.json')
bundle=set(filter(None,args.bundle.split(',')))
bundled=['packs/'+d['file'] for d in manifest.get('dictionaries',[]) if d['id'] in bundle]
prompts=[]
for p in sorted((ROOT/'Data/prompts').glob('*.txt')) if (ROOT/'Data/prompts').exists() else []:
    put(p,'prompts/'+p.name);prompts.append('prompts/'+p.name)

name,build=version()
info={'app':'Habla','version':name,'build':build,
      'engine':{'file':'engine.wasm','bytes':engine.stat().st_size,'sha256':digest(engine)},
      'bundled':bundled,'packs':'packs/packs.json'}
(out/'build.json').write_text(json.dumps(info,ensure_ascii=False,indent=1)+'\n')
files.append('build.json')

# Offline shell: interface, manifests, bundled dictionary, prompts, notices.
shell=['./',*SHELL,*reader,*NOTICES,'build.json','packs/packs.json',*bundled,*prompts,
       *[v for v in voice if v not in VOICE_ON_DEMAND]]
shell=[s for s in shell if s!='sw.js']
h=sha256()
for f in sorted(set(shell)|{'engine.wasm'}):
    if f=='./': continue
    h.update(f.encode()); h.update((out/f).read_bytes())
worker=out/'sw.js'
text=worker.read_text()
assert text.count("const version='habla-shell-dev'")==1 and text.count("const shell=['./','index.html']")==1 and text.count('const sums={}')==1, 'sw.js markers changed'
text=text.replace("const version='habla-shell-dev'",f"const version='habla-shell-{name}-{build}-{h.hexdigest()[:12]}'")
text=text.replace("const shell=['./','index.html']",'const shell='+json.dumps(shell,ensure_ascii=False))
sums={s:'sha256-'+b64encode(sha256((out/('index.html' if s=='./' else s)).read_bytes()).digest()).decode() for s in shell}
text=text.replace('const sums={}','const sums='+json.dumps(sums,ensure_ascii=False))
worker.write_text(text)

# GPL corresponding source for engine.wasm.
src=[*sorted((ROOT/'Vendor/ASR/src').glob('*.rs')),ROOT/'Vendor/ASR/LICENSE',*(ROOT/'Tools/web'/n for n in SOURCE_TOOLS)]
for f in src: put(f,'source/'+str(f.relative_to(ROOT)))
(out/'source/README.txt').write_text(f'''Habla {name} ({build}) · web build sources
TinyASR is GPL-3.0-or-later. Upstream and pack notices are in Credits.txt and Vendor/ASR/LICENSE.
engine.wasm sha256 {info['engine']['sha256']}
To rebuild engine.wasm use Rust with the wasm32-unknown-unknown target and Python 3,
then run Tools/web/build.sh from the project root. The web UI is plain JS, HTML and CSS.
''')
files.append('source/README.txt')
(out/'.nojekyll').write_text('')
files.append('.nojekyll')
total=sum((out/f).stat().st_size for f in files)
if final.exists():
    # Replace contents in place so a running preview server keeps its root.
    for child in final.iterdir():
        shutil.rmtree(child) if child.is_dir() else child.unlink()
else: final.mkdir(parents=True)
for child in out.iterdir(): child.rename(final/child.name)
out.rmdir()
out=final
print('Built',out.relative_to(ROOT),len(files),'files',total,'bytes · Habla',name,build,'· shell',len(shell))
if args.zip:
    target=(ROOT/args.zip).resolve()
    target.parent.mkdir(parents=True,exist_ok=True)
    partial=target.with_suffix('.partial')
    with ZipFile(partial,'w',ZIP_DEFLATED) as z:
        for f in sorted(files): z.write(out/f,f)
    partial.replace(target)
    print('Zip',target.relative_to(ROOT),target.stat().st_size,'bytes')
