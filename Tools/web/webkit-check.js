// Executed in WKWebView by the native test host. No access to real devices.
const wait=ms=>new Promise(r=>setTimeout(r,ms))
const action=a=>document.querySelector('[data-a="'+a+'"]').click()
const assert=(ok,reason)=>{if(!ok)throw Error(reason)}
for(let i=0;i<100&&!document.querySelector('.token small');i++)await wait(50)
assert(document.querySelector('.token small'),'No lookup')
assert(document.body.scrollWidth<=innerWidth,'Overflow')
action('demo')
await wait(1600)
assert(document.querySelector('#feed .speech'),'Demo did not start')
action('stop')
assert(!localStorage.getItem('habla-v1')||!JSON.parse(localStorage['habla-v1']).chats.length,'Demo stored')
action('manual')
document.querySelector('#manual').value='Yo no sabe dónde está.'
action('addManual')
action('suggest')
action('addLesson')
assert(document.querySelector('[data-a=lesson]'),'No task')
const {recognizer,Transcript}=await import('./recognizer.mjs')
const binary=atob(audio),data=Uint8Array.from(binary,c=>c.charCodeAt(0)),offset=binary.indexOf('data')+8
const length=new DataView(data.buffer).getUint32(offset-4,true)
const pcm=Float32Array.from(new Int16Array(data.buffer,offset,length/2),x=>x/32768)
const load=async name=>(await fetch(name)).arrayBuffer()
const init=performance.now()
const engine=await recognizer(load)
const warm=Math.round(performance.now()-init)
const times=[]
for(let j=0;j<3;j++){
 const t=new Transcript(),lines=[],start=performance.now()
 let first=0
 engine.start()
 for(let i=0;i<pcm.length;i+=640){
   const result=t.take(engine.push(pcm.subarray(i,i+640)))
   if(result.draft&&!first)first=i+640
   lines.push(...result.lines)
 }
 lines.push(...t.take(engine.finish()).lines)
 assert(first&&lines.join(' ').includes('tenías razón'),'Unexpected transcript')
 times.push({firstAudioMs:first/16,computeMs:Math.round(performance.now()-start)})
}
// Test the same worker, speech cache and Web Audio resampling pipeline used by
// the PWA. OfflineAudioContext consumes only this in-memory synthetic fixture.
const {download,installed,packName}=await import('./audio.js')
await download(()=>{})
assert(await installed(),'No cached package')
const rendering=new OfflineAudioContext(1,Math.ceil(pcm.length*3),48000)
await rendering.audioWorklet.addModule('./mic.js')
const input=rendering.createBuffer(1,pcm.length,16000)
input.copyToChannel(pcm,0)
const src=rendering.createBufferSource()
src.buffer=input
const worklet=new AudioWorkletNode(rendering,'habla-mic')
const blocks=[]
const drain=new Promise(resolve=>{worklet.port.onmessage=({data})=>data==='end'?resolve():blocks.push(data)})
src.connect(worklet);worklet.connect(rendering.destination)
src.start()
const silent=await rendering.startRendering()
assert(!silent.getChannelData(0).some(x=>x!==0),'Non-silent output')
worklet.port.postMessage('drain')
await Promise.race([drain,wait(500)])
assert(blocks.length>=96,'Missing microphone frames '+blocks.length)
const worker=new Worker('./engine.js',{type:'module'})
const phrases=[]
await new Promise((resolve,reject)=>{
 const watchdog=setTimeout(()=>reject(Error('Worker timed out')),15000)
 worker.onerror=e=>reject(Error('Worker error '+e.message))
 worker.onmessage=({data})=>{
   if(data==='failed')return reject(Error('Worker package error'))
   if(data==='loaded'){worker.postMessage('start');return}
   if(data==='ready'){
     for(const b of blocks)worker.postMessage(b,[b.buffer])
     worker.postMessage('finish')
     return
   }
   if(data.lines)phrases.push(...data.lines)
   if(data.done){clearTimeout(watchdog);resolve()}
 }
 worker.postMessage('load')
})
worker.terminate()
await caches.delete(packName)
assert(phrases.join(' ').includes('tenías razón'),'Worker failed to transcribe')
return JSON.stringify({blocks:blocks.length,workerText:phrases,warm,times,worklet:!!window.AudioWorkletNode,cache:!!window.caches,worker:!!window.Worker,sw:!!navigator.serviceWorker,pass:true})
