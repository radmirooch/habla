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
// A recogniser is {key, files:{engine,model,vad}, lang}; files are [cache, URL].
let warm=null
export function discardWarm(){
  if(!warm)return
  warm.worker.terminate()
  clearTimeout(warm.timer)
  warm=null
}
export function preheat(spec){
  if(warm?.key===spec?.key)return
  discardWarm()
  if(!spec||document.hidden||!globalThis.Worker)return
  try{
    const worker=new Worker('./engine.js',{type:'module'})
    const item=warm={key:spec.key,worker,loaded:false,timer:setTimeout(discardWarm,90000)}
    worker.onmessage=({data})=>{if(item===warm){if(data?.loaded)item.loaded=true;else discardWarm()}}
    worker.onerror=()=>{if(item===warm)discardWarm()}
    worker.postMessage({type:'load',files:spec.files})
  }catch{discardWarm()}
}
document.addEventListener('visibilitychange',()=>{if(document.hidden)discardWarm()})

export class Capture {
  constructor(spec,receive,ready,done,error,level,timing){
    Object.assign(this,{spec,receive,ready,done,error,level,timing,pending:0})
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
          stream.getAudioTracks()[0].onended=()=>this.interrupt()
        }
      })
      const setup=Promise.all([resume,access,ctx.audioWorklet.addModule('./mic.js')])
      setup.catch(()=>{}) // A synchronous worker error may end startup first.
      const cached=warm?.key===this.spec.key?warm:null
      if(cached)warm=null
      if(cached)clearTimeout(cached.timer)
      const worker=this.worker=cached?.worker||new Worker('./engine.js',{type:'module'})
      worker.onerror=()=>this.fail('Не удалось запустить TinyASR. Переустанови пакет.')
      worker.onmessage=({data})=>{
        if(this.dead)return
        if(data?.failed)return this.fail(data.failed)
        if(data?.loaded){
          worker.postMessage({type:'start',lang:this.spec.lang});return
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
      if(!cached)worker.postMessage({type:'load',files:this.spec.files})
      else if(cached.loaded)worker.postMessage({type:'start',lang:this.spec.lang})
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
        // A slow stretch must not end a conversation. The queue holds up to 20 s
        // (500 x 40 ms, about 1.3 MB). Beyond it skip sound until it drains.
        if(this.skipping&&this.pending>50)return
        this.skipping=this.pending>=500
        if(this.skipping){this.skipped?.();return}
        this.pending++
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
      // A call or Siri borrows the audio for a moment. Wait for it to come back.
      ctx.onstatechange=()=>{
        clearTimeout(this.lost)
        if(this.ending||this.dead||ctx.state==='running')return
        ctx.resume().catch(()=>{})
        this.lost=setTimeout(()=>{if(ctx.state!=='running')this.interrupt()},4000)
      }
      this.ready()
    }catch{this.fail('Не удалось запустить аудиоввод. Попробуй снова.')}
  }
  // Ended by the system, not by the person: the conversation stays open.
  interrupt(){if(!this.dead&&!this.ending){this.interrupted=true;this.stop()}}
  stop(){
    if(this.dead||this.ending)return
    this.ending=true
    clearTimeout(this.lost)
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
    clearTimeout(this.timer);clearTimeout(this.lost)
    this.stream?.getTracks().forEach(t=>t.stop())
    this.source?.disconnect()
    this.worker?.terminate()
    this.ctx?.close().catch(()=>{})
  }
}
