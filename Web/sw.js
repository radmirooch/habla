// Offline shell. Tools/web/site.py replaces the version and the file list.
// A new version installs in the background and waits. The page asks the
// user and then sends 'skipWaiting'. Pack caches and data are never touched.
const version='habla-shell-dev'
const shell=['./','index.html']
self.addEventListener('install',e=>e.waitUntil(caches.open(version).then(c=>c.addAll(shell))))
self.addEventListener('message',e=>{if(e.data==='skipWaiting')self.skipWaiting()})
self.addEventListener('activate',e=>e.waitUntil((async()=>{
  for(const key of await caches.keys())if(key.startsWith('habla-shell-')&&key!==version)await caches.delete(key)
  await self.clients.claim()
})()))
self.addEventListener('fetch',e=>{
  const r=e.request
  if(r.method!=='GET'||!r.url.startsWith(self.registration.scope))return
  const url=new URL(r.url)
  if(!shell.some(name=>new URL(name,self.registration.scope).pathname===url.pathname))return
  e.respondWith(caches.open(version).then(async c=>(await c.match(r,{ignoreSearch:true}))||fetch(r)))
})
