export const packName='habla-es-2'
const files={
  'engine.wasm':null,
  'en-es-it-pt.tzf':'93d31b5893148bc52012611ad0075fd84d1b51eee5b32bac8fca39fa1c8afdf3',
  'silero_vad.onnx':'f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31'
}
export async function installed(){
  if(!globalThis.caches)return false
  const cache=await caches.open(packName)
  return (await Promise.all(Object.keys(files).map(f=>cache.match(f)))).every(Boolean)
}
const priorName='habla-es-1'
const sizes={'en-es-it-pt.tzf':36923569,'silero_vad.onnx':2204103}
export async function partialInstall(){
  if(!globalThis.caches)return false
  const cache=await caches.open(packName)
  return (await cache.keys()).length>0||await caches.has(priorName)
}
export async function uninstall(){
  discardWarm()
  for(const name of [packName,priorName])await caches.delete(name)
}
async function bytesFor(name,res,show){
  if(!res.ok)throw Error('Не удалось получить пакет. Проверь соединение.')
  const expected=sizes[name]
  if(!expected||!res.body?.getReader)return res.arrayBuffer()
  const data=new Uint8Array(expected)
  const reader=res.body.getReader()
  let amount=0,last=-1
  try{
    while(true){
      const {value,done}=await reader.read()
      if(done)break
      if(amount+value.byteLength>expected)throw Error('Размер пакета не совпал.')
      data.set(value,amount)
      amount+=value.byteLength
      const percent=Math.floor(100*amount/expected)
      if(percent!==last){show((name.endsWith('tzf')?'Испанский':'Детектор речи')+' · '+percent+' %');last=percent}
    }
    if(amount!==expected)throw Error('Загрузка не завершена. Попробуй снова.')
    return data.buffer
  }finally{reader.releaseLock()}
}
export async function download(show,signal){
  if(!globalThis.caches||!crypto.subtle)throw Error('Для установки открой Habla по HTTPS или на localhost.')
  const cache=await caches.open(packName)
  const old=await caches.has(priorName)?await caches.open(priorName):null
  for(const [name,hash] of Object.entries(files)){
    signal?.throwIfAborted()
    show(name.endsWith('wasm')?'Движок…':name.endsWith('tzf')?'Испанский · 37 МБ…':'Детектор речи…')
    // Resume an interrupted install. Never reuse an unverified model. A new
    // binary can reuse both weights without a second 39 MB transfer.
    const reused=hash&&((await cache.match(name))||(await old?.match(name)))
    const get=()=>fetch(name,{credentials:'omit',cache:'no-store',signal})
    async function verified(res){
      const bytes=await bytesFor(name,res,show)
      if(hash){
        const actual=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',bytes)),n=>n.toString(16).padStart(2,'0')).join('')
        if(actual!==hash)throw Error('Файл повреждён. Попробуй загрузить пакет снова.')
      }else if(!WebAssembly.validate(bytes))throw Error('Браузер не поддерживает этот движок.')
      return bytes
    }
    let bytes
    if(reused){
      try{bytes=await verified(reused)}
      catch{signal?.throwIfAborted();await cache.delete(name);bytes=await verified(await get())}
    }else bytes=await verified(await get())
    signal?.throwIfAborted()
    await cache.put(name,new Response(bytes))
  }
  if(old)await caches.delete(priorName)
}
// Bounded, in-memory round-trip timing. It describes the worker queue only.
// Never store a sample, text, or a microphone level in these measurements.
export class WorkerTiming{
  pending=[]
  histogram=new Uint32Array(251)
  count=0
  // Bounded estimate for first drafts, distinct from worker turnaround.
  // Anchor audio time to the most recently delivered block. A new capture
  // after pause starts a new audio clock but retains the session summary.
  starts=[]
  resetClock(){this.elapsed=0;this.origin=null}
  send(now,duration=40){
    this.pending.push(now)
    this.elapsed=(this.elapsed||0)+duration
    this.origin=now-this.elapsed
  }
  displayed(first,now){
    if(!Number.isFinite(first)||first<0||this.origin==null||first*1000>this.elapsed)return
    const ms=Math.round(now-this.origin-first*1000)
    if(ms<0)return
    if(this.starts.length===100)this.starts.shift()
    this.starts.push(ms)
  }
  firstText(q){return [...this.starts].sort((a,b)=>a-b)[Math.ceil(q*this.starts.length)-1]}
  ack(now){
    if(!this.pending.length)return
    const ms=now-this.pending.shift()
    this.histogram[Math.min(250,Math.max(0,Math.ceil(ms/10)))]++
    this.count++
  }
  percentile(q){
    let n=0
    for(let i=0;i<this.histogram.length;i++){
      n+=this.histogram[i]
      if(n>=Math.ceil(q*this.count))return i===250?'≥ 2490':String(i*10)
    }
  }
}
// Load weights while the user is looking at the dialogue screen. No media
// devices are opened until start(). A used worker never returns to the pool.
let warm=null
export function discardWarm(){
  if(!warm)return
  warm.worker.terminate()
  clearTimeout(warm.timer)
  warm=null
}
export function preheat(){
  if(warm||document.hidden||!globalThis.Worker)return
  try{
    const worker=new Worker('./engine.js',{type:'module'})
    const item=warm={worker,loaded:false,timer:setTimeout(discardWarm,90000)}
    worker.onmessage=({data})=>{if(item===warm){if(data==='loaded')item.loaded=true;else discardWarm()}}
    worker.onerror=()=>{if(item===warm)discardWarm()}
    worker.postMessage('load')
  }catch{discardWarm()}
}
document.addEventListener('visibilitychange',()=>{if(document.hidden)discardWarm()})

export class Capture {
  constructor(receive,ready,done,error,level,timing){
    Object.assign(this,{receive,ready,done,error,level,timing,pending:0})
  }
  fail(message){
    if(this.dead)return
    this.close()
    this.error(message)
  }
  async start(){
    if(!navigator.mediaDevices?.getUserMedia||!globalThis.AudioWorkletNode){
      this.fail('Для микрофона нужен Safari с HTTPS или localhost.');return
    }
    try{
      const ctx=this.ctx=new AudioContext({latencyHint:'interactive'})
      const resume=ctx.resume()
      const access=navigator.mediaDevices.getUserMedia({audio:{channelCount:1},video:false}).then(stream=>{
        if(this.dead)stream.getTracks().forEach(t=>t.stop())
        else{
          this.stream=stream
          stream.getAudioTracks()[0].onended=()=>this.stop()
        }
      })
      const setup=Promise.all([resume,access,ctx.audioWorklet.addModule('./mic.js')])
      setup.catch(()=>{}) // A synchronous worker error may end startup first.
      const cached=warm
      warm=null
      if(cached)clearTimeout(cached.timer)
      const worker=this.worker=cached?.worker||new Worker('./engine.js',{type:'module'})
      worker.onerror=()=>this.fail('Не удалось запустить TinyASR. Переустанови пакет.')
      worker.onmessage=({data})=>{
        if(this.dead)return
        if(data==='failed')return this.fail('Ошибка модели. Попробуй загрузить пакет снова.')
        if(data==='loaded'){
          worker.postMessage('start');return
        }
        if(data==='ready'){
          clearTimeout(this.timer)
          this.started=true
          this.attach()
          return
        }
        if(data.done){
          this.receive(data)
          this.close();this.done()
        }else{
          this.timing?.ack(performance.now())
          this.pending--
          if(data!=='ack')this.receive(data)
        }
      }
      this.timer=setTimeout(()=>this.fail('Движок не ответил. Попробуй снова.'),30000)
      if(!cached)worker.postMessage('load')
      else if(cached.loaded)worker.postMessage('start')
      await setup
      this.prepared=true
      this.attach()
    }catch(e){
      this.fail(e.name==='NotAllowedError'?'Доступ к микрофону закрыт. Разреши его для этого сайта.':'Не удалось включить микрофон. Проверь доступ и аудиоустройство.')
    }
  }
  attach(){
    if(!this.prepared||!this.started||this.dead||this.mic||this.ending)return
    try{
      const {ctx,worker}=this
      const mic=this.mic=new AudioWorkletNode(ctx,'habla-mic',{channelCount:1,channelCountMode:'explicit'})
      this.timing?.resetClock()
      let tick=0
      mic.port.onmessage=({data:block})=>{
        if(this.dead||this.flushing)return
        if(block==='end')return this.flush()
        // Bound lag by audio duration (80 x 40 ms) independently of text updates.
        if(++this.pending>80)return this.fail('Движок отстаёт. Сеанс остановлен, подтверждённый текст сохранён.')
        if(++tick%2===0){
          let energy=0
          for(const x of block)energy+=x*x
          this.level?.(Math.sqrt(energy/block.length),this.pending)
        }
        this.timing?.send(performance.now(),block.length/16)
        this.onBlock?.(block)
        worker.postMessage(block,[block.buffer])
      }
      this.source=ctx.createMediaStreamSource(this.stream)
      this.source.connect(mic)
      mic.connect(ctx.destination)
      ctx.onstatechange=()=>{if(!this.ending&&ctx.state==='interrupted')this.stop()}
      this.ready()
    }catch{this.fail('Не удалось запустить аудиоввод. Попробуй снова.')}
  }
  stop(){
    if(this.dead||this.ending)return
    this.ending=true
    this.stream?.getTracks().forEach(t=>t.stop())
    if(!this.mic){this.close();this.done();return}
    this.mic.port.postMessage('drain')
    this.timer=setTimeout(()=>this.flush(),120)
  }
  flush(){
    if(this.flushing||this.dead)return
    this.flushing=true
    clearTimeout(this.timer)
    this.mic.disconnect()
    this.worker.postMessage('finish')
    this.timer=setTimeout(()=>this.fail('Не удалось завершить последнюю фразу.'),10000)
  }
  close(){
    this.dead=true
    if(this.timing)this.timing.pending=[]
    clearTimeout(this.timer)
    this.stream?.getTracks().forEach(t=>t.stop())
    this.source?.disconnect()
    this.worker?.terminate()
    this.ctx?.close().catch(()=>{})
  }
}
