"""Exercise the native network code with fictional messages on localhost only."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import os,subprocess,threading,json
requests=[]
class Handler(BaseHTTPRequestHandler):
    def log_message(self,*args):pass
    def do_POST(self):
        requests.append(self.path)
        assert self.headers.get('Authorization')=='Bearer synthetic-token'
        assert not self.headers.get('Cookie')
        req=json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        assert req['model']=='test-only' and req['stream'] is False
        assert len(req['messages'])==2
        user=req['messages'][-1]
        assert user['role']=='user' and user['content'] in ('Hola','Yo no sabe.')
        if self.path[1:].isdigit():
            self.send_response(int(self.path[1:]))
            if self.path=='/307':self.send_header('Location','/forbidden')
            self.end_headers()
            return
        assert self.path in ('/chat','/bad')
        text='¿Querés tomar un café?' if user['content']=='Hola' else json.dumps(dict(
            topic='Saber',correction='Yo no sé.',note='Правильная форма sé',prompt='Ella ___ hablar.',answer='sabe'))
        payload={} if self.path=='/bad' else {'choices':[{'message':{'content':text,'role':'assistant'}}]}
        body=json.dumps(payload).encode()
        self.send_response(200)
        self.send_header('Content-Type','application/json')
        self.send_header('Content-Length',str(len(body)))
        self.end_headers()
        self.wfile.write(body)
with ThreadingHTTPServer(('127.0.0.1',0),Handler) as server:
    threading.Thread(target=server.serve_forever,daemon=True).start()
    subprocess.run([os.environ.get('HABLA_OUT','.build/mac-r')+'/teacher-test',str(server.server_port)],check=True,timeout=30)
    server.shutdown()
    assert requests==['/chat','/chat','/307','/401','/429','/503','/bad']
