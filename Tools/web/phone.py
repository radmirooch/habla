"""Start a temporary preview of the packaged PWA only."""
import argparse, datetime, time, mimetypes, re, secrets, signal, subprocess, threading, zipfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit
from assets import TYPES

parser=argparse.ArgumentParser()
parser.add_argument('--until',type=datetime.datetime.fromisoformat)
parser.add_argument('--show-qr',action='store_true',help='Open the QR image on this Mac')
parser.add_argument('--check',action='store_true',help='Check local packaged assets without starting a tunnel')
args=parser.parse_args()
deadline=args.until.timestamp() if args.until else time.time()+1800
if deadline<=time.time():
    parser.error('Deadline must be in the future')
build = Path(__file__).resolve().parents[2]/'.build'
prefix = '/' + secrets.token_urlsafe(20) + '/'
with zipfile.ZipFile(build/'Habla-Web.zip') as bundle:
    files = {name:bundle.read(name) for name in bundle.namelist() if not name.endswith('/') and not name.startswith(('source/','.'))}
ASSETS = sorted(files)
class Preview(BaseHTTPRequestHandler):
    def log_message(self,*args): pass
    def do_GET(self):
        path = urlsplit(self.path).path
        name = (path[len(prefix):] or 'index.html') if path.startswith(prefix) else ''
        if name not in files:
            return self.send_error(404)
        body = files[name]
        self.send_response(200)
        self.send_header('Content-Type',TYPES.get(Path(name).suffix) or mimetypes.guess_type(name)[0] or 'application/octet-stream')
        self.send_header('Content-Length',str(len(body)))
        self.send_header('Cache-Control','private, no-cache')
        self.send_header('Referrer-Policy','no-referrer')
        self.send_header('X-Robots-Tag','noindex, nofollow')
        self.send_header('Permissions-Policy','microphone=(self), camera=(), geolocation=()')
        self.send_header('X-Frame-Options','DENY')
        self.end_headers()
        if self.command=='GET': self.wfile.write(body)
    do_HEAD=do_GET

with ThreadingHTTPServer(('127.0.0.1',0),Preview) as server:
    threading.Thread(target=server.serve_forever,daemon=True).start()
    origin='http://127.0.0.1:'+str(server.server_port)
    if args.check:
        from http.client import HTTPConnection
        conn=HTTPConnection('127.0.0.1',server.server_port,timeout=5)
        for asset in ('',*ASSETS):
            conn.request('GET',prefix+asset)
            response=conn.getresponse()
            assert response.status==200 and response.read()==files[asset or 'index.html']
        for path in ('/',prefix+'../AGENTS.md',prefix+'source/Tools/web/build.sh',prefix+'.local/JOURNAL.md',prefix+'Habla-Web.zip'):
            conn.request('GET',path)
            response=conn.getresponse()
            assert response.status==404
            response.read()
        conn.close()
        server.shutdown()
        print('PASS · packaged assets and restricted paths')
        raise SystemExit
    proc=subprocess.Popen(['cloudflared','tunnel','--no-autoupdate','--protocol','http2','--url',origin],stderr=subprocess.STDOUT,stdout=subprocess.PIPE,text=True)
    def stop(*args):
        server.shutdown()
        proc.terminate()
    signal.signal(signal.SIGTERM,stop)
    signal.signal(signal.SIGHUP,stop)
    signal.signal(signal.SIGINT,stop)
    timer=threading.Timer(max(0,deadline-time.time()),stop)
    timer.daemon=True
    timer.start()
    print('Ссылка действует до',datetime.datetime.fromtimestamp(deadline).astimezone().strftime('%H:%M'),flush=True)
    url=None
    qr=None
    connected=False
    announced=False
    try:
        for line in proc.stdout:
            match=re.search(r'https://[a-z0-9-]+\.trycloudflare\.com',line)
            if match:
                url=match.group()+prefix
                qr=build/('phone-qr-'+str(int(deadline))+'.png')
                subprocess.run(['qrencode','-s','10','-o',str(qr),url],check=True)
            if 'Registered tunnel connection' in line: connected=True
            if connected and qr and not announced:
                announced=True
                print('Открой камерой iPhone или перейди по ссылке',url,sep='\n',flush=True)
                print('Safari → Поделиться → На экран Домой. Загрузи речь с иконки до отключения ссылки.',flush=True)
                if args.show_qr: subprocess.run(['/usr/bin/open',str(qr)],check=False)
            if 'ERR ' in line or 'failed to' in line: print(line[:350],flush=True)
    finally:
        timer.cancel()
        stop()
        try: proc.wait(timeout=15)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
    if not announced:
        raise SystemExit('Нет временной ссылки. Проверь доступ в интернет и повтори запуск.')
