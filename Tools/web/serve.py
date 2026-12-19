from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import os, argparse, ssl, ipaddress
parser=argparse.ArgumentParser()
parser.add_argument('--bind',default='127.0.0.1',type=ipaddress.IPv4Address)
parser.add_argument('--cert',type=lambda path: Path(path).resolve())
parser.add_argument('--key',type=lambda path: Path(path).resolve())
parser.add_argument('--root',default='.build/mobile',help='Built site directory (Tools/web/site.py)')
parser.add_argument('--port',type=int)
parser.add_argument('--max-age',type=int,help='Let browsers reuse files for N seconds, like GitHub Pages (600)')
args=parser.parse_args()
tls=None
if args.cert or args.key:
    if not (args.cert and args.key):
        parser.error('Supply both --cert and --key')
    tls=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    tls.load_cert_chain(args.cert,args.key)
if not args.bind.is_loopback and not (tls and any(args.bind in ipaddress.ip_network(net) for net in ('10.0.0.0/8','172.16.0.0/12','192.168.0.0/16'))):
    parser.error('Use loopback or a private LAN IP with a trusted certificate and key')
root=(Path(__file__).resolve().parents[2]/args.root).resolve()
from assets import TYPES
class Handler(SimpleHTTPRequestHandler):
    def __init__(self,*a,**k):
        super().__init__(*a,directory=str(root),**k)
    extensions_map={**SimpleHTTPRequestHandler.extensions_map,**TYPES}
    def send_head(self):
        file=Path(self.translate_path(self.path)).resolve()
        if file==root:
            file=(root/'index.html').resolve()
        # Only regular files inside the site, no dot files, no listings.
        if root not in file.parents or not file.is_file() or any(part.startswith('.') for part in file.relative_to(root).parts) or file in (args.cert,args.key):
            self.send_error(404)
            return None
        return super().send_head()
    def end_headers(self):
        self.send_header("Cache-Control",f"max-age={args.max_age}" if args.max_age else "no-cache")
        self.send_header("X-Content-Type-Options","nosniff")
        self.send_header("Referrer-Policy","no-referrer")
        self.send_header("Permissions-Policy","microphone=(self), camera=(), geolocation=()")
        super().end_headers()
    def list_directory(self,path):
        self.send_error(404)
    def log_message(self,*args):
        pass
port=args.port or (8443 if tls else 8765)
server=ThreadingHTTPServer((str(args.bind),port),Handler)
if tls:
    server.socket=tls.wrap_socket(server.socket,server_side=True)
print(f"{'https' if tls else 'http'}://{args.bind}:{port}/",flush=True)
server.serve_forever()
