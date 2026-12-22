const cacheName='habla-voices-1',key='habla-owner-1'
const weights={'voice.onnx':'ce2c5db3fb2c438f1d58de35577c951bc27ea0d41ef74968de4a480a1a59e39b','ort-wasm-simd-threaded.wasm':'71aef04959c5c1b6de461b6538e2058e306610034a85aad2742d0c7fd4533fe4'}
export async function installVoice(signal){
 const cache=await caches.open(cacheName)
 for(const [file,digest] of Object.entries(weights)){
   const old=await cache.match(file)
   const response=old||await fetch(file,{signal,credentials:'omit',cache:'no-store'})
   if(!response.ok)throw Error('Не удалось загрузить модель голоса.')
   const buffer=await response.arrayBuffer()
   const hash=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',buffer)),x=>x.toString(16).padStart(2,'0')).join('')
   if(hash!==digest){await cache.delete(file);throw Error('Файл модели повреждён. Повтори загрузку.')}
   signal.throwIfAborted()
   if(!old)await cache.put(file,new Response(buffer))
 }
}
export async function readyVoice(){
 if(!globalThis.caches||!await caches.has(cacheName))return false
 const c=await caches.open(cacheName)
 return (await Promise.all(Object.keys(weights).map(k=>c.match(k)))).every(Boolean)
}
const dot=(a,b)=>a.reduce((n,x,i)=>n+x*b[i],0)
// Voices are told apart without a sample: owner may be null, and others may
// have an empty place where a voice turned out to be the owner's.
export function identify(owner,others,v){
 if(!v)return -1
 const mine=owner?dot(owner,v):-1,scores=others.map(g=>g?dot(g,v):-1),top=Math.max(-1,...scores)
 if(mine>=.54&&mine>top+.09)return 0
 if(top>=.49&&top>mine+.09&&scores.filter(x=>x>top-.08).length===1)return scores.indexOf(top)+1
 if(mine<.36&&top<.35&&others.length<5)return others.push(v)
 return -1
}
// Two people inside one reply? The beginning and the end are compared with each
// other and with the voices already known: in noise one person's ends may differ
// and still both be closest to the same voice.
export function oneVoice(known,ends){
 if(!ends)return true
 const near=e=>known.reduce((best,g,i)=>{const s=g?dot(g,e):-1;return s>best[1]?[i,s]:best},[-1,-1])
 const [a,s]=near(ends[0]),[b,t]=near(ends[1]),both=Math.min(s,t)
 if(a>=0&&a!==b&&both>=.4)return false
 return dot(...ends)>=.35||a>=0&&a===b&&both>=.3
}
export function owner(){
 try{
   const v=JSON.parse(localStorage.getItem(key))
   return Array.isArray(v)&&v.length===256&&v.every(Number.isFinite)&&Math.abs(dot(v,v)-1)<.001?v:null
 }catch{return null}
}
// plan:start
export const prompts = [
    "Hola, buenos días. Hoy quiero practicar mi español. Tengo unos minutos libres y me gustaría hablar de mi día.",
    "¿Tenés tiempo para tomar un café? ¿Dónde nos encontramos? ¿Te parece bien a las seis o preferís un poco más tarde?",
    "¡Qué buena noticia! No lo puedo creer. Hace mucho que quería ir a ese concierto con todos mis amigos.",
    "Ayer salí temprano de casa, crucé la plaza y tomé el colectivo. Cuando llegué al trabajo todavía no había nadie.",
    "Расскажи по-испански, что ты обычно делаешь утром. Говори в своём темпе все десять секунд.",
    "Расскажи по-испански что видно из окна. Говори естественно десять секунд.",
    "Задай несколько вопросов другу на тему «о любимом блюде». Говори естественно десять секунд.",
    "Расскажи по-испански как прошёл вчерашний день. Говори естественно десять секунд.",
    "Расскажи по-испански о планах на выходные. Говори естественно десять секунд.",
    "Задай несколько вопросов другу на тему «как пройти до метро». Говори естественно десять секунд.",
    "Расскажи по-испански о любимом месте в городе. Говори естественно десять секунд.",
    "Расскажи по-испански каким был последний отпуск. Говори естественно десять секунд.",
    "Задай несколько вопросов другу на тему «о фильме, который понравился». Говори естественно десять секунд.",
    "Расскажи по-испански что купишь в магазине. Говори естественно десять секунд.",
    "Расскажи по-испански чем займёшься вечером. Говори естественно десять секунд.",
    "Задай несколько вопросов другу на тему «как готовишь завтрак». Говори естественно десять секунд.",
    "Расскажи по-испански какую музыку любишь. Говори естественно десять секунд.",
    "Расскажи по-испански что сейчас на столе. Говори естественно десять секунд.",
    "Задай несколько вопросов другу на тему «какая сегодня погода». Говори естественно десять секунд.",
    "Расскажи по-испански о своём увлечении. Говори естественно десять секунд.",
    "Расскажи по-испански как ты учишь испанский. Говори естественно десять секунд.",
    "Задай несколько вопросов другу на тему «что обычно заказываешь в кафе». Говори естественно десять секунд.",
    "Расскажи по-испански о поездке мечты. Говори естественно десять секунд.",
    "Расскажи по-испански о смешном случае. Говори естественно десять секунд.",
    "Задай несколько вопросов другу на тему «как прошла неделя». Говори естественно десять секунд.",
    "Расскажи по-испански что возьмёшь в дорогу. Говори естественно десять секунд.",
    "Расскажи по-испански о любимой книге. Говори естественно десять секунд.",
    "Задай несколько вопросов другу на тему «каким будет твой идеальный день». Говори естественно десять секунд.",
    "Расскажи по-испански что хочешь попробовать впервые. Говори естественно десять секунд."
]
export const control = "Esta tarde voy a caminar por la costa. Si hace buen tiempo, me quedo a ver el atardecer y vuelvo a casa en bicicleta."
export const rounds = [
    6,
    30
]
// plan:end
export function center(vectors){
 const bad=()=>Error('Образцы отличаются. Убедись, что говоришь только ты. Повтори шаг.')
 if(!vectors.length||!vectors.every(v=>v?.length===256&&Math.abs(dot(v,v)-1)<.001))throw bad()
 const total=vectors.reduce((a,b)=>a.map((v,i)=>v+b[i]),Array(256).fill(0)),n=Math.hypot(...total)
 const profile=total.map(x=>x/n)
 if(!vectors.every(v=>dot(profile,v)>=.48&&dot(vectors[0],v)>.38))throw bad()
 return profile
}
export function saveOwner(vectors,check){
 if(!rounds.includes(vectors.length/2+1)||check?.length!==2)throw Error('Пройди знакомство целиком.')
 const profile=center(vectors)
 if(!check.every(v=>v?.length===256&&Math.abs(dot(v,v)-1)<.001&&dot(profile,v)>=.54))throw Error('Нужны два совпадения. Повтори контрольную фразу. Профиль не изменён.')
 localStorage.setItem(key,JSON.stringify(profile))
}
export async function removeVoice(){localStorage.removeItem(key);if(globalThis.caches)await caches.delete(cacheName)}
const blend=(old,n,v)=>{const sum=old.map((x,i)=>x*Math.max(1,n)+v[i]),size=Math.hypot(...sum);return sum.map(x=>x/size)}
// Numbers only, and only after the person agreed to keep them.
export function rememberOwner(v){localStorage.setItem(key,JSON.stringify(v))}
export class VoiceEngine{
 constructor(){this.worker=new Worker('./voice-worker.js');this.tail=Promise.resolve();this.others=[];this.votes=new Map();this.mine=this.base=null;this.remember=false;this.busy=0;this.reset()}
 // Every confident match makes the picture of that voice more accurate.
 // votes keeps which reply added what, so that a correction can take it back.
 label(sample,row={}){
   const {v,ends}=sample||{}
   if(!v||!oneVoice([this.mine,...this.others],ends))return -1
   const tag=identify(this.mine,this.others,v),n=this.count(tag)
   if(tag===0)this.mine=blend(this.mine,this.base?30:n,v)
   else if(tag>0&&n)this.others[tag-1]=blend(this.others[tag-1],n,v)
   if(tag>=0)this.votes.set(row,{tag,v})
   return tag
 }
 count(tag){let n=0;for(const x of this.votes.values())if(x.tag===tag)n++;return n}
 get said(){return this.count(0)}
 known(v){this.mine=this.base=v}
 // The person pointed at a voice: this is me. Later replies follow it.
 claim(tag){
   if(!this.others[tag-1])return false
   // The consent was given for the voice that was mine before.
   this.base=null;this.remember=false;this.others[tag-1]=null
   for(const [row,x] of this.votes)if(x.tag===0)this.votes.delete(row);else if(x.tag===tag)x.tag=0
   this.rebuild()
   return true
 }
 // «Not me»: the reply no longer shapes my voice, now or after a later claim.
 // With none left my voice is forgotten.
 deny(row){
   const vote=this.votes.get(row)
   this.votes.delete(row)
   if(vote?.tag===0)this.rebuild()
 }
 rebuild(){
   const mine=[...this.votes.values()].filter(x=>x.tag===0)
   const first=this.base?.map(x=>x*30)||Array(256).fill(0)
   if(!mine.length){this.mine=this.base;if(!this.base)this.remember=false;return}
   const sum=mine.reduce((a,{v})=>a.map((x,i)=>x+v[i]),first),size=Math.hypot(...sum)
   this.mine=sum.map(x=>x/size)
 }
 reset(){this.total=0;this.blocks=[]}
 append(a){
   this.blocks.push({start:this.total,pcm:a.slice()})
   this.total+=a.length
   while(this.blocks.length>500)this.blocks.shift()
 }
 slice(start,end){
   // The last six seconds are enough for a long sentence.
   const z=Math.min(this.total,Math.ceil(end*16000)+640),a=Math.max(this.blocks[0]?.start??z,Math.floor(start*16000)-480,z-96000)
   if(z-a<12800)return null
   const out=new Float32Array(z-a)
   for(const {start:i,pcm} of this.blocks)if(i<z&&i+pcm.length>a)out.set(pcm.subarray(Math.max(0,a-i),z-i),Math.max(0,i-a))
   return out
 }
 encode(pcm,training=false){
   if(this.busy>=4||this.closed)return Promise.resolve(null)
   this.busy++
   const run=this.tail.then(()=>new Promise((resolve,reject)=>{
     if(this.closed){resolve(null);return}
     const fail=()=>{clearTimeout(timer);this.worker.terminate();this.closed=true;reject(Error('Не удалось запустить модель голоса. Проверь пакет и доступную память.'))}
     const timer=setTimeout(fail,25000)
     this.worker.onerror=fail
     this.worker.onmessage=({data})=>{clearTimeout(timer);if(data==='failed')fail();else resolve(data)}
     this.stopPending=()=>{clearTimeout(timer);resolve(null)}
     this.worker.postMessage({pcm,training},[pcm.buffer])
   }))
   this.tail=run.catch(()=>{}).finally(()=>this.busy--)
   return run
 }
 close(){this.closed=true;this.stopPending?.();this.worker.terminate();this.others=[];this.votes.clear();this.mine=this.base=null;this.reset()}
}
export async function collect(signal,status){
 const context=new AudioContext({latencyHint:'interactive'})
 let stream,timer
 const cleanup=()=>{clearTimeout(timer);stream?.getTracks().forEach(t=>t.stop());if(context.state!=='closed')context.close().catch(()=>{})}
 signal.addEventListener('abort',cleanup,{once:true})
 try{
   const resumed=context.resume()
   const get=navigator.mediaDevices.getUserMedia({audio:{channelCount:1}}).then(s=>{stream=s;if(signal.aborted||context.state==='closed')cleanup()})
   await Promise.all([resumed,get,context.audioWorklet.addModule('./mic.js')])
   signal.throwIfAborted()
   const source=context.createMediaStreamSource(stream)
   const node=new AudioWorkletNode(context,'habla-mic',{channelCount:1,channelCountMode:'explicit'})
   const samples=new Float32Array(160000)
   let n=0
   await new Promise((resolve,reject)=>{
     signal.addEventListener('abort',()=>reject(signal.reason),{once:true})
     timer=setTimeout(()=>reject(Error('Микрофон не передаёт звук.')),12500)
     node.port.onmessage=({data})=>{
       if(n>=samples.length||signal.aborted)return
       samples.set(data,n);n+=data.length

       status('Слушаю · '+Math.ceil((160000-n)/16000)+' с')
       if(n>=samples.length)resolve()
     }
     source.connect(node);node.connect(context.destination)
   })
   for(const a of [0,80000]){
     let sound=0,clipped=0
     for(let i=a;i<a+80000;i+=320){
       const frame=samples.subarray(i,i+320)
       if(dot(frame,frame)>.008)sound++
       for(const x of frame)if(!Number.isFinite(x)||Math.abs(x)>=.995)clipped++
     }
     if(clipped>=800)throw Error('Звук искажён. Отодвинь микрофон.')
     if(sound<65)throw Error('Говори все десять секунд. Повтори ближе к микрофону.')
   }
   return samples
 }finally{cleanup()}
}
