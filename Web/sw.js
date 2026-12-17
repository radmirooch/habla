const version='habla-shell-3'
const shell=['./','voices.js','voice-worker.js','ort.wasm.min.js','ort-wasm-simd-threaded.mjs','WeSpeaker-LICENSE.txt','ORT-LICENSE.txt','roadmap.html','index.html','style.css','app.js','model.js','phrases.js','transfer.js','audio.js','engine.js','recognizer.mjs','mic.js','icon.png','manifest.webmanifest','words.json','Credits.txt','TinyASR-GPL.txt','Silero-MIT.txt']
self.addEventListener('install',e=>e.waitUntil(caches.open(version).then(c=>c.addAll(shell))))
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
