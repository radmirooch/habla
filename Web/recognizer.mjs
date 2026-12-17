// One isolated engine per worker. No audio files or speech web services.
export async function recognizer(get) {
  const {instance:{exports:w}} = await WebAssembly.instantiate(await get('engine.wasm'))
  const bytes = () => new Uint8Array(w.memory.buffer)
  const decode = p => {
    const b = bytes(), end = b.indexOf(0,p)
    if (!p || end < 0) throw Error('Нет результата TinyASR')
    return new TextDecoder().decode(b.subarray(p,end))
  }
  function copy(input) {
    const p=w.reserve(input.byteLength)
    if(!p) throw Error('Не хватает памяти')
    bytes().set(new Uint8Array(input),p)
    return [p,input.byteLength]
  }
  const model=copy(await get('en-es-it-pt.tzf')), vad=copy(await get('silero_vad.onnx'))
  const error=w.reserve(512), ptr=w.tinyasr_load(...model,...vad,error,512)
  w.release(...model); w.release(...vad)
  if(!ptr) throw Error(decode(error))
  w.release(error,512)
  const [lang]=copy(new Uint8Array([101,115,0]))
  const pcm=w.reserve(4096*4)
  let session
  return {
    start(low=1){
      if(session) throw Error('Сеанс уже начат')
      session=w.tinyasr_session_new(ptr,lang,lang,0,4,low)
      if(!session) throw Error('Испанский недоступен')
    },
    push(samples){
      if(!session || samples.length>4096) throw Error('Ошибка аудиоблока')
      new Float32Array(w.memory.buffer,pcm,samples.length).set(samples)
      return JSON.parse(decode(w.tinyasr_session_push(session,pcm,samples.length)))
    },
    finish(){
      const result=JSON.parse(decode(w.tinyasr_session_finish(session)))
      w.tinyasr_session_free(session); session=0
      return result
    }
  }
}
export class Transcript {
  end=-Infinity
  draft=[]
  first=null
  take(events){
    const emptyBefore=!this.draft.length
    this.spans=[]
    this.first=null
    const lines=[]
    for(const e of events){
      const newer=w=>(w.start+w.end)/2>this.end
      if(e.type==='partial'){
        const input=[...e.open,...e.tail], fresh=input.filter(newer)
        // A late update for the previous sentence must not clear the new one.
        if(!input.length||fresh.length)this.draft=fresh
      }
      if(e.type==='commit'){
        const words=e.words.filter(newer)
        if(!words.length) continue
        if(emptyBefore&&this.first===null)this.first=words[0].start
        this.spans.push(words)
        lines.push(words.map(w=>w.text).join(' '))
        this.end=words.at(-1).end
        this.draft=this.draft.filter(newer)
      }
    }
    if(emptyBefore&&this.first===null&&this.draft.length)this.first=this.draft[0].start
    return {lines,draft:this.draft.map(w=>w.text).join(' ')}
  }
}
