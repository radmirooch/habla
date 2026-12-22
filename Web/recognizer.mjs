// One isolated engine per worker. No audio files or speech web services.
// Errors marked safe carry no recognised text and may be shown to the user.
export const safe=message=>Object.assign(Error(message),{safe:true})
export async function recognizer(get,files={engine:'engine.wasm',model:'en-es-it-pt.tzf',vad:'silero_vad.onnx'}) {
  const {instance:{exports:w}} = await WebAssembly.instantiate(await get(files.engine))
  const bytes = () => new Uint8Array(w.memory.buffer)
  const decode = p => {
    const b = bytes(), end = b.indexOf(0,p)
    if (!p || end < 0) throw safe('Нет результата TinyASR')
    return new TextDecoder().decode(b.subarray(p,end))
  }
  function copy(input) {
    const p=w.reserve(input.byteLength)
    if(!p) throw safe('Не хватает памяти')
    bytes().set(new Uint8Array(input),p)
    return [p,input.byteLength]
  }
  const parse = p => {
    try { return JSON.parse(decode(p)) } catch(e) { throw e.safe ? e : safe('Движок вернул неожиданный ответ') }
  }
  const model=copy(await get(files.model)), vad=copy(await get(files.vad))
  const error=w.reserve(512), ptr=w.tinyasr_load(...model,...vad,error,512)
  w.release(...model); w.release(...vad)
  if(!ptr) throw safe('Модель не загружена: '+decode(error).slice(0,200))
  w.release(error,512)
  const languages=[]
  for(let i=0;i<w.tinyasr_lang_count(ptr);i++){const p=w.tinyasr_lang(ptr,i);if(p)languages.push(decode(p))}
  const pcm=w.reserve(4096*4)
  let session
  return {
    languages,
    start(lang='es',low=1){
      if(session) throw safe('Сеанс уже начат')
      if(languages.length&&!languages.includes(lang)) throw safe('Язык «'+String(lang).slice(0,20)+'» недоступен в этой модели')
      const code=new TextEncoder().encode(lang+'\0'), [p,n]=copy(code)
      session=w.tinyasr_session_new(ptr,p,p,0,4,low)
      w.release(p,n)
      if(!session) throw safe('Не удалось начать распознавание')
    },
    push(samples){
      if(!session || samples.length>4096) throw safe('Ошибка аудиоблока')
      new Float32Array(w.memory.buffer,pcm,samples.length).set(samples)
      return parse(w.tinyasr_session_push(session,pcm,samples.length))
    },
    finish(){
      const result=parse(w.tinyasr_session_finish(session))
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
    return {lines,start:this.draft[0]?.start??null,draft:this.draft.map(w=>w.text).join(' ')}
  }
}
