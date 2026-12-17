// Versioned learning data on this device. IndexedDB holds schema 2 and later.
// Schema 1 lived in localStorage 'habla-v1'. It is copied, never edited, and
// stays as a backup until a later release. Data from a newer, unknown schema
// is shown read-only and never overwritten.
export const SCHEMA=2
export const LEGACY='habla-v1'
const FALLBACK='habla-v2', NAME='habla', STORE='kv'
export const NEWER='Данные созданы более новой версией Habla. Обнови приложение. Сейчас изменения не сохраняются.'
const UNREADABLE='Не удалось прочитать сохранённые данные. Они не изменены, новые изменения не сохраняются.'

export function empty(){
 return {version:SCHEMA,language:'es',words:[],chats:[],lessons:[],mode:'Под словами',timing:false,font:21,
  ai:null,retention:'forever',experiments:{},packs:{models:[],dictionaries:[]}}
}
const list=x=>Array.isArray(x)?x:[]
const presetFor=url=>/^http:\/\/(localhost|127\.0\.0\.1|\[::1\]):11434\//.test(url)?'ollama':/^http:\/\/(localhost|127\.0\.0\.1|\[::1\]):1234\//.test(url)?'lmstudio':'custom'
// Each step takes schema n and returns schema n+1. Add a step, raise SCHEMA.
export const migrations={
 1:d=>({...empty(),...d,version:2,language:'es',
   words:list(d.words).map(w=>({...w,lang:w.lang||'es'})),
   chats:list(d.chats).map(c=>({...c,lang:c.lang||'es'})),
   lessons:list(d.lessons).map(l=>({...l,lang:l.lang||'es'})),
   ai:d.ai?.url?{enabled:true,provider:'openai-compatible',preset:presetFor(d.ai.url),url:d.ai.url,model:d.ai.model||''}:null})
}
export function migrate(data){
 if(!data||typeof data!=='object'||!Number.isInteger(data.version)||data.version<1)throw Error('Неизвестный формат данных')
 let d=JSON.parse(JSON.stringify(data))
 while(d.version<SCHEMA){
   const step=migrations[d.version]
   if(!step)throw Error('Нет миграции для версии '+d.version)
   d=step(d)
 }
 return d
}
// Fill fields that a current-schema record may lack. Never drops unknown fields.
function complete(d){
 const base=empty()
 for(const k of Object.keys(base))if(d[k]===undefined)d[k]=base[k]
 for(const k of ['words','chats','lessons'])d[k]=list(d[k])
 d.packs={models:list(d.packs?.models),dictionaries:list(d.packs?.dictionaries),...d.packs}
 d.experiments=d.experiments&&typeof d.experiments==='object'?d.experiments:{}
 return d
}
// A newer record is displayed only when it still looks like the known shape.
function view(d){
 try{
   const copy=complete(JSON.parse(JSON.stringify(d)))
   if([copy.words,copy.chats,copy.lessons].every(Array.isArray))return copy
 }catch{}
 return empty()
}

function request(r){return new Promise((resolve,reject)=>{r.onsuccess=()=>resolve(r.result);r.onerror=()=>reject(r.error)})}
async function indexed(){
 if(!globalThis.indexedDB)throw Error('IndexedDB недоступен')
 const open=indexedDB.open(NAME,1)
 open.onupgradeneeded=()=>open.result.createObjectStore(STORE)
 const db=await new Promise((resolve,reject)=>{
   open.onsuccess=()=>resolve(open.result);open.onerror=()=>reject(open.error);open.onblocked=()=>reject(Error('Хранилище занято другой вкладкой'))
 })
 db.onversionchange=()=>db.close()
 const run=(mode,fn)=>new Promise((resolve,reject)=>{
   const t=db.transaction(STORE,mode,{durability:'relaxed'}),r=fn(t.objectStore(STORE))
   t.commit?.()
   t.oncomplete=()=>resolve(r?.result);t.onerror=()=>reject(t.error);t.onabort=()=>reject(t.error||Error('Запись прервана'))
 })
 return {kind:'indexeddb',
  get:key=>run('readonly',s=>s.get(key)),
  put:(key,value)=>run('readwrite',s=>s.put(value,key)),
  remove:key=>run('readwrite',s=>s.delete(key))}
}
// Used only when the browser refuses IndexedDB. The quota is small (~5 MB).
function local(){
 return {kind:'localstorage',
  get:async key=>JSON.parse(localStorage.getItem(FALLBACK+(key==='data'?'':'-'+key))||'null')??undefined,
  put:async (key,value)=>localStorage.setItem(FALLBACK+(key==='data'?'':'-'+key),JSON.stringify(value)),
  remove:async key=>localStorage.removeItem(FALLBACK+(key==='data'?'':'-'+key))}
}

let backend=null,readOnly=false
export const status={readOnly:false,message:'',migrated:false,backend:''}
function result(data,extra={}){
 readOnly=!!extra.readOnly
 Object.assign(status,{readOnly,message:extra.message||'',migrated:!!extra.migrated,backend:backend?.kind||''})
 return data
}
export async function load(){
 try{backend=await indexed()}catch{backend=local()}
 let stored
 try{stored=await backend.get('data')}
 catch{return result(empty(),{readOnly:true,message:'Не удалось открыть хранилище браузера. Изменения не сохраняются.'})}
 if(stored){
   if(!Number.isInteger(stored.version))return result(empty(),{readOnly:true,message:UNREADABLE})
   if(stored.version>SCHEMA)return result(view(stored),{readOnly:true,message:NEWER})
   if(stored.version===SCHEMA)return result(complete(stored))
   const next=complete(migrate(stored))
   try{await backend.put('backup-v'+stored.version,stored);await backend.put('data',next)}
   catch{return result(next,{readOnly:true,message:'Не удалось обновить формат данных. Старая копия сохранена.'})}
   return result(next,{migrated:true})
 }
 let legacy=null
 try{legacy=localStorage.getItem(LEGACY)}catch{}
 if(legacy==null)return result(empty())
 let parsed
 try{parsed=JSON.parse(legacy)}catch{return result(empty(),{readOnly:true,message:UNREADABLE})}
 if(!parsed||!Number.isInteger(parsed.version))return result(empty(),{readOnly:true,message:UNREADABLE})
 if(parsed.version>SCHEMA)return result(view(parsed),{readOnly:true,message:NEWER})
 let next
 try{next=complete(migrate(parsed))}catch{return result(empty(),{readOnly:true,message:UNREADABLE})}
 // The legacy key is the backup. It is removed only by «Стереть данные».
 try{await backend.put('data',next);await backend.put('meta',{migratedFrom:LEGACY,schema:parsed.version,at:Date.now()})}
 catch{return result(next,{readOnly:true,message:'Не удалось перенести данные в новое хранилище. Старые данные не изменены.'})}
 return result(next,{migrated:true})
}
// Each save starts its IndexedDB transaction at once. IndexedDB applies
// readwrite transactions in order, and a closing page lets them finish.
let last=Promise.resolve()
export function save(data){
 if(readOnly)return Promise.reject(Error(status.message||'Только чтение'))
 if(!backend)return Promise.reject(Error('Хранилище не открыто'))
 const write=backend.put('data',data)
 last=write.catch(()=>{})
 return write
}
export async function wipe(){
 readOnly=false
 await last
 Object.assign(status,{readOnly:false,message:'',migrated:false})
 for(const key of ['data','meta','backup-v1'])await backend?.remove(key).catch(()=>{})
 try{localStorage.removeItem(LEGACY);localStorage.removeItem(FALLBACK)}catch{}
}
// For tests and diagnostics: the stored record, not the in-memory state.
export async function peek(){await last;return backend?.get('data')}
export async function persist(){
 try{return navigator.storage?.persist?await navigator.storage.persist():false}catch{return false}
}
