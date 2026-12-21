// Offline shell. Tools/web/site.py replaces the version and the file list.
// The page requests activation only when safe. Don't auto-switch other tabs.
const version='habla-shell-dev'
const shell=['./','index.html']
// sha256 of each file, also filled in by site.py. Hosts let browsers reuse a
// file for minutes, so a release could otherwise be assembled from old files.
const sums={}
async function install(){
 const cache=await caches.open(version)
 await cache.addAll(shell.map(name=>new Request(name,{cache:'reload',...(sums[name]?{integrity:sums[name]}:{})})))
 if(!self.registration.active)return
 // An update cannot become waiting (or auto-activate on last-tab close)
 // until its exact WASM is available. The initial install remains on demand.
 const {engine}=await (await cache.match('build.json')).json()
 const engines=await caches.open('habla-engine-'+engine.sha256)
 const header='X-Habla-Sha256'
 if((await engines.match(engine.file))?.headers.get(header)===engine.sha256)return
 const response=await fetch(engine.file,{cache:'no-store',credentials:'omit'})
 if(!response.ok)throw Error('Engine unavailable')
 const bytes=await response.arrayBuffer()
 const hash=await crypto.subtle.digest('SHA-256',bytes)
 const hex=Array.from(new Uint8Array(hash),b=>b.toString(16).padStart(2,'0')).join('')
 if(bytes.byteLength!==engine.bytes||hex!==engine.sha256||!WebAssembly.validate(bytes))throw Error('Invalid engine')
 await engines.put(engine.file,new Response(bytes,{headers:{[header]:hex,'Content-Type':'application/wasm'}}))
}
self.addEventListener('install',e=>e.waitUntil(install()))
self.addEventListener('message',e=>{
 if(e.data==='skipWaiting')e.waitUntil(self.skipWaiting())
 if(e.data==='autoUpdate')e.waitUntil((async()=>{
   const windows=await self.clients.matchAll({type:'window',includeUncontrolled:true})
   const local=windows.filter(w=>w.url.startsWith(self.registration.scope))
   if(local.length===1&&local[0].id===e.source?.id)await self.skipWaiting()
 })())
})
self.addEventListener('activate',e=>e.waitUntil((async()=>{
  const cache=await caches.open(version)
  const {engine}=await (await cache.match('build.json')).json()
  for(const key of await caches.keys()){
    if(key.startsWith('habla-shell-')&&key!==version)await caches.delete(key)
    if(engine?.sha256&&(key==='habla-engine'||key.startsWith('habla-engine-'))&&key!=='habla-engine-'+engine.sha256)await caches.delete(key)
  }
  await self.clients.claim()
})()))
self.addEventListener('fetch',e=>{
  const r=e.request
  if(r.method!=='GET'||!r.url.startsWith(self.registration.scope))return
  const url=new URL(r.url)
  if(!shell.some(name=>new URL(name,self.registration.scope).pathname===url.pathname))return
  e.respondWith(caches.open(version).then(async c=>(await c.match(r,{ignoreSearch:true}))||fetch(r)))
})
