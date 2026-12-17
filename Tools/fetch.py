import json,concurrent.futures,pathlib,hashlib,subprocess
t=json.load(open("Tools/tinyasr-tree.json"))
def fetch(i):
 p=i['path']
 if i['type']!='blob' or p.startswith('web') or p.startswith('models') and 'en-es-it-pt' not in p and 'silero_vad' not in p:return
 f=pathlib.Path('Vendor/ASR')/p
 f.parent.mkdir(parents=True,exist_ok=True)
 if not f.exists():subprocess.run(['curl','-fsSL','--retry','3','https://raw.githubusercontent.com/dkaraush/tinyasr/'+t['sha']+'/'+p,'-o',str(f)],check=True)
 b=f.read_bytes()
 assert hashlib.sha1(('blob %d\0'%len(b)).encode()+b).hexdigest()==i['sha'],p
 print(p,flush=True)
with concurrent.futures.ThreadPoolExecutor(6) as e:list(e.map(fetch,t['tree']))
