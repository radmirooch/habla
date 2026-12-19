#!/usr/bin/env python3
"""Generate or check Data/packs.json, the manifest of language packs.

    python3 Tools/packs.py            # write Data/packs.json from the files in Data/
    python3 Tools/packs.py --check    # exit 1 if the manifest and the files disagree

Sizes and SHA-256 are computed from the files: models in Data/ (not in Git, fetched by
Tools/fetch.py), dictionaries in Data/dict/. The languages of a TinyASR model are read
from the .tzf header and must match the list below. Format: docs/PACKS.md.
"""
import hashlib,json,struct,sys
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
DATA=ROOT/'Data'
MANIFEST=DATA/'packs.json'
SCHEMA=1
TARGET='ru'
TINYASR='https://github.com/dkaraush/tinyasr'

MODELS=[
    {'id':'tinyasr-en-es-it-pt','engine':'tinyasr','file':'en-es-it-pt.tzf',
     'languages':['en','es','it','pt'],'license':'GPL-3.0-or-later','source':TINYASR},
    {'id':'silero-vad','engine':'vad','file':'silero_vad.onnx',
     'license':'MIT','source':'https://github.com/snakers4/silero-vad','required':True},
]
WIKTIONARY={'license':'CC BY-SA 4.0','source':'Wiktionary (ru) via kaikki.org'}
DICTIONARIES=[{'id':l+'-'+TARGET,'from':l,'to':TARGET,'file':'dict/%s-%s.json'%(l,TARGET),**WIKTIONARY}
              for l in ('es','en','it','pt')]
OWN={'license':'CC BY-SA 4.0','source':'Habla'}
DIALECTS=[{'id':c,'from':'es','to':TARGET,'name':n,'file':'dialects/%s.json'%c,**OWN}
          for c,n in (('es-AR','Аргентина'),('es-ES','Испания'),('es-MX','Мексика'))]
LANGUAGES=[
    {'code':'es','name':'Испанский','native':'Español','model':'tinyasr-en-es-it-pt','dictionary':'es-ru',
     'speech':{'apple':['es-ES','es-MX','es-AR']},'features':['grammar','phrasebook','regions']},
    {'code':'en','name':'Английский','native':'English','model':'tinyasr-en-es-it-pt','dictionary':'en-ru',
     'speech':{'apple':['en-US','en-GB']},'features':[]},
    {'code':'it','name':'Итальянский','native':'Italiano','model':'tinyasr-en-es-it-pt','dictionary':'it-ru',
     'speech':{'apple':['it-IT']},'features':[]},
    {'code':'pt','name':'Португальский','native':'Português','model':'tinyasr-en-es-it-pt','dictionary':'pt-ru',
     'speech':{'apple':['pt-BR','pt-PT']},'features':[]},
]
FEATURES={'grammar','phrasebook','regions'}

def digest(path):
    h=hashlib.sha256()
    with open(path,'rb') as f:
        for block in iter(lambda:f.read(1<<20),b''):h.update(block)
    return h.hexdigest()

def tzf_languages(path):
    """Language codes stored in a TZF3+ model header ("lang.K" text settings)."""
    with open(path,'rb') as f:head=f.read(1<<20)
    if head[:4] not in (b'TZF3',b'TZF4',b'TZF5',b'TZF6',b'TZF7'):return None
    try:return header(head)
    except (struct.error,UnicodeDecodeError):return None

def header(head):
    p=4
    def u32():
        nonlocal p
        v=struct.unpack_from('<I',head,p)[0];p+=4;return v
    def text():
        nonlocal p
        n=struct.unpack_from('<H',head,p)[0];p+=2
        v=head[p:p+n].decode('utf-8');p+=n;return v
    cfg={}
    for _ in range(u32()):
        k=text();cfg[k]=struct.unpack_from('<i',head,p)[0];p+=4
    settings={}
    for _ in range(u32()):
        k=text();settings[k]=text()
    return [settings['lang.%d'%i] for i in range(cfg.get('n_langs',0)) if 'lang.%d'%i in settings]

def entries(path):
    return len(json.loads(path.read_bytes()))

def build():
    problems=[]
    models=[]
    for m in MODELS:
        path=DATA/m['file']
        if not path.exists():
            problems.append('missing model %s (run python3 Tools/fetch.py)'%path.relative_to(ROOT));continue
        item={'id':m['id'],'engine':m['engine'],'file':m['file'],'bytes':path.stat().st_size,'sha256':digest(path)}
        if m['engine']=='tinyasr':
            found=tzf_languages(path)
            if found is not None and sorted(found)!=sorted(m['languages']):
                problems.append('%s lists %s, the file has %s'%(m['file'],m['languages'],found))
            item['languages']=m['languages']
        item.update({k:m[k] for k in ('license','source','required') if k in m})
        models.append(item)
    dictionaries=[]
    for d in DICTIONARIES:
        path=DATA/d['file']
        if not path.exists():
            problems.append('missing dictionary %s (python3 Tools/dictionary.py %s)'%(path.relative_to(ROOT),d['from']));continue
        dictionaries.append({'id':d['id'],'from':d['from'],'to':d['to'],'file':d['file'],'bytes':path.stat().st_size,
                             'sha256':digest(path),'entries':entries(path),'license':d['license'],'source':d['source']})
    dialects=[]
    for d in DIALECTS:
        path=DATA/d['file']
        dialects.append({**d,'bytes':path.stat().st_size,'sha256':digest(path),'entries':entries(path)})
    mt=json.loads((ROOT/'Tools/translators.json').read_text())
    for part in mt['parts'].values():
        for f in part:
            path=DATA/f['file']
            if not path.exists():problems.append('missing %s (run python3 Tools/translator.py)'%f['file'])
            elif digest(path)!=f['sha256'] or path.stat().st_size!=f['bytes']:problems.append('%s does not match Tools/translators.json'%f['file'])
    translator={**mt,'parts':{k:[{x:f[x] for x in ('file','bytes','sha256','role')} for f in v] for k,v in mt['parts'].items()}}
    manifest={'schema':SCHEMA,'target':TARGET,'models':models,'dictionaries':dictionaries,'dialects':dialects,'translator':translator,'languages':LANGUAGES}
    return manifest,problems+consistency(manifest)

def consistency(manifest):
    """Every language has a model that lists it, a dictionary into the target and known features."""
    problems=[]
    models={m['id']:m for m in manifest.get('models',[])}
    dictionaries={d['id']:d for d in manifest.get('dictionaries',[])}
    codes=[l.get('code') for l in manifest.get('languages',[])]
    if len(codes)!=len(set(codes)):problems.append('duplicate language codes')
    for l in manifest.get('languages',[]):
        code=l.get('code')
        m=models.get(l.get('model'))
        if not m:problems.append('%s: unknown model %s'%(code,l.get('model')))
        elif code not in m.get('languages',[]):problems.append('%s: model %s does not list it'%(code,m['id']))
        d=l.get('dictionary')
        if d is not None:
            if d not in dictionaries:problems.append('%s: unknown dictionary %s'%(code,d))
            elif dictionaries[d]['from']!=code or dictionaries[d]['to']!=manifest.get('target'):
                problems.append('%s: dictionary %s is %s-%s'%(code,d,dictionaries[d]['from'],dictionaries[d]['to']))
        if not l.get('name') or not l.get('native'):problems.append('%s: name and native name are required'%code)
        unknown=set(l.get('features',[]))-FEATURES
        if unknown:problems.append('%s: unknown features %s'%(code,sorted(unknown)))
    for item in manifest.get('models',[])+manifest.get('dictionaries',[]):
        if not item.get('license') or not item.get('source'):problems.append('%s: license and source are required'%item.get('id'))
        if Path(item.get('file','')).is_absolute() or '..' in Path(item.get('file','')).parts:
            problems.append('%s: file must be relative to the packs folder'%item.get('id'))
    if not any(m.get('engine')=='vad' and m.get('required') for m in manifest.get('models',[])):
        problems.append('no required VAD model')
    return problems

def dump(manifest):
    return json.dumps(manifest,ensure_ascii=False,indent=1)+'\n'

def main(argv):
    check='--check' in argv
    manifest,problems=build()
    if check:
        if not MANIFEST.exists():
            problems.append('missing %s (run python3 Tools/packs.py)'%MANIFEST.relative_to(ROOT))
        else:
            try:current=json.loads(MANIFEST.read_bytes())
            except ValueError as e:current=None;problems.append('packs.json is not valid JSON: %s'%e)
            if current is not None:
                problems+=['packs.json: '+p for p in consistency(current) if 'packs.json: '+p not in problems]
                if current!=manifest:
                    for key in ('schema','target','languages','dialects','translator'):
                        if current.get(key)!=manifest.get(key):problems.append('packs.json: %s differs from Tools/packs.py'%key)
                    for kind in ('models','dictionaries'):
                        have={x.get('id'):x for x in current.get(kind,[])}
                        for x in manifest[kind]:
                            old=have.pop(x['id'],None)
                            if old is None:problems.append('packs.json: %s %s is missing'%(kind,x['id']))
                            else:
                                for k in x:
                                    if old.get(k)!=x[k]:problems.append('packs.json: %s %s: %s is %r, file has %r'%(kind,x['id'],k,old.get(k),x[k]))
                        for extra in have:problems.append('packs.json: %s %s has no file'%(kind,extra))
                    if not problems:problems.append('packs.json differs from the generated manifest')
        for p in problems:print('FAIL',p)
        if problems:return 1
        print('PASS packs.json · %d models · %d dictionaries · %d languages'%(len(manifest['models']),len(manifest['dictionaries']),len(manifest['languages'])))
        return 0
    if problems:
        for p in problems:print('FAIL',p)
        return 1
    MANIFEST.write_text(dump(manifest),encoding='utf-8')
    print('wrote',MANIFEST.relative_to(ROOT))
    for x in manifest['models']+manifest['dictionaries']:
        print('  %-22s %10d  %s'%(x['id'],x['bytes'],x['sha256'][:16]))
    return 0

if __name__=='__main__':
    sys.exit(main(sys.argv[1:]))
