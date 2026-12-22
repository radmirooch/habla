import {languageCode as CODE} from './model.js'
// Language packs. File names, sizes and hashes come only from packs/packs.json
// and build.json. Every download is checked by size and SHA-256 before it is
// stored. User packs stay on this device and are removed individually.
export const ROOT='packs/'
export const PACKS='habla-packs-1', ENGINE='habla-engine', USER_MODELS='habla-user-models', USER_DICTS='habla-user-dicts'
const LEGACY=['habla-es-2','habla-es-1']
const HASH='X-Habla-Sha256'
export const MAX_DICTIONARY=30*1024*1024, MAX_MODEL=600*1024*1024
export const fail=message=>Object.assign(Error(message),{user:true})

export async function loadCatalog(){
 const r=await fetch(ROOT+'packs.json',{credentials:'omit'})
 if(!r.ok)throw fail('Каталог пакетов недоступен. Открой Habla с подключением.')
 const c=await r.json()
 if(c?.schema!==1||!Array.isArray(c.models)||!Array.isArray(c.languages))throw fail('Каталог пакетов в неизвестном формате. Обнови Habla.')
 c.dictionaries=Array.isArray(c.dictionaries)?c.dictionaries:[]
 return c
}
// Written at packaging time: app version, engine hash and bundled files.
export async function loadBuild(){
 try{
   const r=await fetch('build.json',{credentials:'omit'})
   return r.ok?await r.json():null
 }catch{return null}
}
export function languageName(code){
 try{const n=new Intl.DisplayNames(['ru'],{type:'language'}).of(code.replace('_','-'));if(n&&n!==code)return n[0].toUpperCase()+n.slice(1)}catch{}
 return code.toUpperCase()
}
// Catalog languages first, then languages found only in the user's own packs.
export function languages(catalog,user){
 const out=new Map()
 for(const l of catalog?.languages||[])if(typeof l?.code==='string')out.set(l.code,{features:[],...l})
 const add=code=>{if(!out.has(code))out.set(code,{code,name:languageName(code),native:code,features:[],user:true})}
 for(const m of user?.models||[])for(const code of m.languages||[])add(code)
 for(const d of user?.dictionaries||[])add(d.from)
 return [...out.values()]
}
const spec=(cache,url,item={})=>({cache,url,sha256:item.sha256||null,bytes:item.bytes||0,name:item.name||item.id||url,item})
export function engineSpec(build){return spec(build?.engine?.sha256?ENGINE+'-'+build.engine.sha256:ENGINE,build?.engine?.file||'engine.wasm',{...build?.engine,id:'engine',name:'Движок TinyASR'})}
export function vadSpec(catalog){
 const m=catalog?.models.find(x=>x.engine==='vad')
 return m?spec(PACKS,ROOT+m.file,{...m,name:'Детектор речи'}):null
}
export function catalogModel(catalog,id){
 const m=catalog?.models.find(x=>x.id===id&&x.engine==='tinyasr')
 return m?spec(PACKS,ROOT+m.file,{...m,name:'TinyASR '+(m.languages||[]).join('-')}):null
}
export function userModel(m){return spec(USER_MODELS,m.url,{...m,name:m.name||'Своя модель'})}
// Candidate recognisers for one language, catalog first.
export function modelsFor(code,catalog,user){
 const lang=languages(catalog,user).find(l=>l.code===code)
 const list=[]
 const m=lang?.model&&catalogModel(catalog,lang.model)
 if(m)list.push(m)
 for(const u of user?.models||[])if(u.languages?.includes(code))list.push(userModel(u))
 return list
}
export function dictionaryFor(code,catalog){
 const lang=catalog?.languages.find(l=>l.code===code)
 const d=lang?.dictionary&&catalog.dictionaries.find(x=>x.id===lang.dictionary)
 return d?spec(PACKS,ROOT+d.file,{...d,name:'Словарь '+d.from.toUpperCase()+' → '+d.to.toUpperCase()}):null
}
export function dialectsFor(code,catalog){
 return (catalog?.dialects||[]).filter(d=>d.from===code).map(d=>spec(PACKS,ROOT+d.file,d))
}
// Phrase translation: the engine plus one or two models (through English).
export function translatorFor(code,catalog){
 const t=catalog?.translator,route=t?.routes?.[code]
 if(!route)return null
 const file=f=>spec(PACKS,ROOT+f.file,{...f,id:f.file,name:'Перевод фраз'})
 const group=k=>Object.fromEntries(t.parts[k].map(f=>[f.role,file(f)]))
 const engine=group('engine'),parts=route.map(k=>[k,group(k)])
 const at=o=>Object.fromEntries(Object.entries(o).map(([k,s])=>[k,[s.cache,s.url]]))
 return {list:[engine,...parts.map(p=>p[1])].flatMap(o=>Object.values(o)),files:{engine:at(engine),route:parts.map(([k,o])=>[k,at(o)])}}
}
export const bundled=(s,build)=>!!s&&(build?.bundled||[]).includes(s.url)

async function match(s){
 if(!globalThis.caches)return null
 return (await caches.open(s.cache)).match(new URL(s.url,location.href))
}
// Present and, when the manifest gives a hash, stored with that same hash.
export async function installed(s){
 const r=await match(s)
 return !!r&&(!s.sha256||r.headers.get(HASH)===s.sha256)
}
const hex=buffer=>Array.from(new Uint8Array(buffer),n=>n.toString(16).padStart(2,'0')).join('')
export async function sha256(bytes){return hex(await crypto.subtle.digest('SHA-256',bytes))}
async function store(s,bytes,hash){
 await (await caches.open(s.cache)).put(new URL(s.url,location.href),new Response(bytes,{headers:{[HASH]:hash,'Content-Type':'application/octet-stream'}}))
}
// Packs installed by Habla 0.14 and earlier sit in a flat cache. Reuse a
// file there only after its hash matches the manifest.
export async function adopt(s){
 if(!globalThis.caches||!s?.sha256||await installed(s))return false
 const base=s.url.split('/').pop()
 for(const name of s.item.id==='engine'?[ENGINE,...LEGACY]:LEGACY){
   if(!await caches.has(name))continue
   const r=await (await caches.open(name)).match(new URL(base,location.href))
   if(!r)continue
   const bytes=await r.arrayBuffer()
   if(await sha256(bytes)===s.sha256){await store(s,bytes,s.sha256);return true}
 }
 return false
}
export async function legacyPresent(){
 if(!globalThis.caches)return false
 for(const name of LEGACY)if(await caches.has(name))return true
 return false
}
export async function dropLegacy(){for(const name of LEGACY)await caches.delete(name)}

async function receive(s,res,show){
 if(!res.ok)throw fail('Не удалось получить «'+s.name+'». Проверь соединение.')
 const expected=s.bytes
 if(!expected||!res.body?.getReader)return res.arrayBuffer()
 const data=new Uint8Array(expected)
 const reader=res.body.getReader()
 let amount=0,last=-1
 try{
   while(true){
     const {value,done}=await reader.read()
     if(done)break
     if(amount+value.byteLength>expected)throw fail('Размер пакета не совпал.')
     data.set(value,amount)
     amount+=value.byteLength
     const percent=Math.floor(100*amount/expected)
     if(percent!==last){show(s.name+' · '+percent+' %');last=percent}
   }
   if(amount!==expected)throw fail('Загрузка не завершена. Попробуй снова.')
   return data.buffer
 }finally{reader.releaseLock()}
}
// Download what is missing. Verified files stay if a later file fails.
export async function download(list,show=()=>{},signal,onStored=()=>{}){
 if(!globalThis.caches||!crypto.subtle)throw fail('Для установки открой Habla по HTTPS или на localhost.')
 for(const s of list){
   signal?.throwIfAborted()
   if(await installed(s)||await adopt(s))continue
   show(s.name+(s.bytes?' · '+size(s.bytes):'')+'…')
   const res=await fetch(s.url,{credentials:'omit',cache:'no-store',signal})
   const bytes=await receive(s,res,show)
   if(s.bytes&&bytes.byteLength!==s.bytes)throw fail('Размер пакета не совпал.')
   const hash=await sha256(bytes)
   if(s.sha256&&hash!==s.sha256)throw fail('Файл повреждён. Попробуй загрузить пакет снова.')
   if(s.url.endsWith('.wasm')&&!WebAssembly.validate(bytes))throw fail('Браузер не поддерживает этот движок.')
   signal?.throwIfAborted()
   await store(s,bytes,hash)
   onStored(s)
 }
}
export async function remove(s){if(globalThis.caches)await (await caches.open(s.cache)).delete(new URL(s.url,location.href))}
const packCache=name=>[PACKS,ENGINE,...LEGACY].includes(name)||name.startsWith(ENGINE+'-')
export async function removeAll(){
 if(!globalThis.caches)return
 for(const name of await caches.keys())if(packCache(name))await caches.delete(name)
}
export async function anyStored(){
 if(!globalThis.caches)return false
 for(const name of await caches.keys())if(packCache(name)&&(await (await caches.open(name)).keys()).length)return true
 return false
}
export const size=n=>n>=1048576?(n/1048576).toFixed(n>=10485760?0:1).replace('.',',')+' МБ':Math.max(1,Math.round(n/1024))+' КБ'

// Dictionaries map a lower-case form to [lemma, meaning]. User entries win.
const lower=s=>s.toLowerCase().normalize('NFC').trim().replace(/\s+/gu,' ')
// A previous verified dictionary stays readable offline until its replacement
// has passed the size and hash checks in download().
export async function previousDictionary(s){
 if(!s.url.startsWith(ROOT+'dict/'))return false
 const r=await match(s)
 const hash=r?.headers.get(HASH)
 return !!r?.ok&&!!hash&&hash!==s.sha256
}
export async function readDictionary(s,build){
 const r=bundled(s,build)?await fetch(s.url,{credentials:'omit'}):await match(s)
 if(!r?.ok)return null
 return r.json()
}
export async function userDictionary(d){
 const r=await match(spec(USER_DICTS,d.url))
 return r?r.json():null
}
export function checkDictionary(file){
 const bad=why=>fail('Словарь не подходит: '+why+'. Данные не изменены.')
 if(!file||typeof file!=='object'||Array.isArray(file)||file.habla_dictionary!==1)throw bad('нужен JSON с полем "habla_dictionary": 1')
 if(typeof file.from!=='string'||!CODE.test(file.from))throw bad('поле "from" должно быть кодом языка, например fr')
 if(file.to!=='ru')throw bad('сейчас поддерживается перевод только на русский ("to": "ru")')
 for(const k of ['name','license'])if(file[k]!=null&&(typeof file[k]!=='string'||file[k].length>200))throw bad('поле "'+k+'" должно быть короткой строкой')
 if(!file.entries||typeof file.entries!=='object'||Array.isArray(file.entries))throw bad('нужен объект "entries"')
 const entries={}
 let n=0
 for(const [form,value] of Object.entries(file.entries)){
   const key=lower(form)
   if(typeof value?.[1]==='string'&&value[1].length>600)throw bad('перевод «'+form.slice(0,40)+'» длиннее 600 символов')
   if(!key||key.length>120||!Array.isArray(value)||value.length<2||typeof value[0]!=='string'||typeof value[1]!=='string'||value[0].length>200||!value[1].trim())
     throw bad('запись «'+form.slice(0,40)+'» должна иметь вид ["лемма", "значение"]')
   // «Lima» and «lima» are one form here: keep both meanings.
   if(Object.hasOwn(entries,key)){
     const old=entries[key]
     if(!old[1].split(' · ').includes(value[1]))old[1]=[old[1],value[1]].sort().join(' · ')
     if(old[1].length>600)throw bad('у «'+form.slice(0,40)+'» несколько переводов, вместе длиннее 600 символов')
     continue
   }
   entries[key]=[value[0],value[1]]
   if(++n>3000000)throw bad('слишком много записей')
 }
 if(!n)throw bad('нет ни одной записи')
 return {from:file.from,to:file.to,name:(file.name||'Свой словарь '+file.from.toUpperCase()).slice(0,200),license:(file.license||'').slice(0,200),entries,count:n}
}
export async function importDictionary(blob,id){
 if(blob.size>MAX_DICTIONARY)throw fail('Словарь больше 30 МБ.')
 let file
 try{file=JSON.parse(await blob.text())}catch{throw fail('Не удалось прочитать JSON словаря. Данные не изменены.')}
 const d=checkDictionary(file)
 const url='user-dicts/'+id+'.json', body=JSON.stringify(d.entries)
 if(!globalThis.caches)throw fail('Хранилище браузера недоступно.')
 await (await caches.open(USER_DICTS)).put(new URL(url,location.href),new Response(body,{headers:{'Content-Type':'application/json'}}))
 return {id,from:d.from,to:d.to,name:d.name,license:d.license,entries:d.count,bytes:body.length,url,added:Date.now()}
}
// Also files of an import that was interrupted before it was registered.
export async function removeUserFiles(){
 if(globalThis.caches)for(const name of [USER_MODELS,USER_DICTS])await caches.delete(name)
}
export async function removeUser(kind,item){
 if(globalThis.caches)await (await caches.open(kind==='model'?USER_MODELS:USER_DICTS)).delete(new URL(item.url,location.href))
}
// Store a user model, then ask a worker which languages it contains.
export async function importModel(blob,id,files){
 if(blob.size>MAX_MODEL)throw fail('Модель больше 600 МБ.')
 if(blob.size<1024)throw fail('Файл слишком маленький для модели TinyASR.')
 const head=new Uint8Array(await blob.slice(0,4).arrayBuffer())
 if(String.fromCharCode(...head.slice(0,3))!=='TZF')throw fail('Это не модель TinyASR (.tzf).')
 const bytes=await blob.arrayBuffer()
 const hash=await sha256(bytes)
 const s=spec(USER_MODELS,'user-models/'+id+'.tzf')
 await store(s,bytes,hash)
 try{
   const langs=await inspect({...files,model:[s.cache,s.url]})
   if(!langs.length)throw fail('В модели не найдено ни одного языка.')
   return {id,name:(blob.name||'Своя модель').replace(/\.tzf$/i,'').slice(0,80),languages:langs,bytes:blob.size,sha256:hash,url:s.url,added:Date.now()}
 }catch(e){await remove(s);throw e}
}
function inspect(files){
 return new Promise((resolve,reject)=>{
   const w=new Worker('./engine.js',{type:'module'})
   const end=(fn,v)=>{clearTimeout(t);w.terminate();fn(v)}
   const t=setTimeout(()=>end(reject,fail('Модель не ответила. Проверь файл и свободную память.')),60000)
   w.onerror=()=>end(reject,fail('Не удалось запустить движок для проверки модели.'))
   w.onmessage=({data})=>{
     if(data?.loaded)end(resolve,data.languages||[])
     else end(reject,fail(data?.failed||'Модель не загрузилась.'))
   }
   w.postMessage({type:'load',files})
 })
}
// Look up a compound only after trying the exact spelling. Keep the parts
// visible: their meanings are not a translation of the whole expression.
export function wordPair(dict,lang,key){
 const get=w=>Object.hasOwn(dict,w)?dict[w]:null
 const exact=get(key)
 if(exact||key.includes(' '))return exact
 key=key.replaceAll('’',"'")
 if(get(key))return get(key)
 let base,part
 if(lang==='en'&&key.endsWith("'s")){
   base=key.slice(0,-2);part="'s — принадлежность или is / has"
 }else if(lang==='it'){
   const match=key.match(/^(l|un|d|dell|all|nell|sull|dall)'([aeiouàèéìòù].+)$/u)
   if(!match)return null
   const prefix={l:'артикль',un:'артикль',d:'из, от, о',dell:'из, от, о',all:'к, в',nell:'в, на',sull:'на, о',dall:'из, от'}
   base=match[2];part=match[1]+"' — "+prefix[match[1]]
 }else if(lang==='es'||lang==='pt'){
   const m=lang==='es'?key.match(/^(.+(?:ar|er|ir|ír|ándo|iéndo|yéndo)|ir)(me|te|se|nos|os|lo|la|los|las|le|les)$/u)
                      :key.match(/^(.+)-([a-z]+)$/u)
   if(!m)return null
   const suffix=lang==='es'?{me:'меня, мне',te:'тебя, тебе',se:'себя, себе',nos:'нас, нам',os:'вас, вам',lo:'его, это',la:'её',los:'их',las:'их',le:'ему, ей',les:'им'}
     :{me:'меня, мне',te:'тебя, тебе',se:'себя, себе',nos:'нас, нам',vos:'вас, вам',o:'его, это',a:'её',os:'их',as:'их',lhe:'ему, ей',lhes:'им',lo:'его, это',la:'её',los:'их',las:'их'}
   if(!Object.hasOwn(suffix,m[2]))return null
   base=m[1].replace(/ándo$/,'ando').replace(/éndo$/,'endo')
   if(lang==='pt'&&m[2].startsWith('l')&&!m[2].startsWith('lh'))
     base=base.replace(/á$/,'ar').replace(/ê$/,'er').replace(/i$/,'ir')
   const lemma=get(base)?.[0]
   if(!lemma||!/(?:ar|er|ir|ír)$/.test(lemma))return null
   part=m[2]+' — '+suffix[m[2]]
 }else return null
 const pair=get(base)
 return pair?[pair[0],(base+' — '+pair[1].split(' · ')[0]+' · '+part).slice(0,600)]:null
}
