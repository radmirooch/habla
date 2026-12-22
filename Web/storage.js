// Versioned learning data on this device. IndexedDB holds schema 2 and later.
// Keep schema 1 through migration and verify it before cleanup. A newer schema
// is shown read-only and never overwritten.
export const SCHEMA=2
export const LEGACY='habla-v1'
const FALLBACK='habla-v2', NAME='habla', STORE='kv'
export const NEWER='Данные созданы более новой версией Habla. Обнови приложение. Сейчас изменения не сохраняются.'
const UNREADABLE='Не удалось открыть или проверить хранилище Habla. Проверь доступ к данным браузера.'

export function empty(){
 return {version:SCHEMA,language:'es',words:[],chats:[],lessons:[],mode:'Под словами',timing:false,font:21,theme:'auto',dialects:{},
  ai:null,retention:'forever',experiments:{},packs:{models:[],dictionaries:[]}}
}
const presetFor=url=>/^http:\/\/(localhost|127\.0\.0\.1|\[::1\]):11434\//.test(url)?'ollama':/^http:\/\/(localhost|127\.0\.0\.1|\[::1\]):1234\//.test(url)?'lmstudio':'custom'
// Each step takes schema n and returns schema n+1. Add a step, raise SCHEMA.
export const migrations={
 1:d=>({...empty(),...d,version:2,language:'es',
   words:d.words.map(w=>({...w,lang:w.lang||'es'})),
   chats:d.chats.map(c=>({...c,lang:c.lang||'es'})),
   lessons:d.lessons.map(l=>({...l,lang:l.lang||'es'})),
   ai:d.ai?.url?{enabled:true,provider:'openai-compatible',preset:presetFor(d.ai.url),url:d.ai.url,model:d.ai.model||''}:null})
}
function validate(d){
 const object=x=>x&&typeof x==='object'&&!Array.isArray(x)
 const string=x=>typeof x==='string'
 const array=(a,test)=>Array.isArray(a)&&a.every(x=>object(x)&&test(x))
 if(!object(d)||!Number.isInteger(d.version)||!array(d.words,w=>string(w.key)&&string(w.meaning))||
   !array(d.chats,c=>string(c.id)&&Number.isFinite(c.date)&&array(c.rows,r=>string(r.id)&&string(r.text)))||
   !array(d.lessons,l=>string(l.id)&&string(l.source)&&Array.isArray(l.questions)&&l.questions.every(q=>Array.isArray(q)&&q.length===2&&q.every(string)))||
   (d.language!==undefined&&!string(d.language))||
   (d.packs!==undefined&&(!object(d.packs)||!array(d.packs.models,m=>Array.isArray(m.languages)&&m.languages.every(string)&&string(m.url))||
     !array(d.packs.dictionaries,x=>string(x.from)&&string(x.url)))))throw Error(UNREADABLE)
}
export function migrate(data){
 if(!data||typeof data!=='object'||!Number.isInteger(data.version)||data.version<1)throw Error('Неизвестный формат данных')
 if(data.version<=SCHEMA)validate(data)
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
 validate(d)
 const base=empty()
 for(const k of Object.keys(base))if(d[k]===undefined)d[k]=base[k]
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

async function indexed(name=NAME){
 if(!globalThis.indexedDB)throw Error('IndexedDB недоступен')
 const open=indexedDB.open(name,1)
 open.onupgradeneeded=()=>open.result.createObjectStore(STORE)
 const db=await new Promise((resolve,reject)=>{
   open.onsuccess=()=>resolve(open.result);open.onerror=()=>reject(open.error);open.onblocked=()=>reject(Error('Хранилище занято другой вкладкой'))
 })
 db.onversionchange=()=>db.close()
 const run=(mode,fn)=>new Promise((resolve,reject)=>{
   const t=db.transaction(STORE,mode),r=fn(t.objectStore(STORE))
   // Chrome can finish a transaction before a large value has been decoded.
   // Wait for the request as well as the transaction, including write errors.
   let ready=!r, complete=false, value
   if(r)r.onsuccess=()=>{value=r.result;ready=true;if(complete)resolve(value)}
   if(mode==='readwrite')t.commit?.()
   t.oncomplete=()=>{complete=true;if(ready)resolve(value)}
   t.onerror=()=>reject(t.error);t.onabort=()=>reject(t.error||Error('Запись прервана'))
 })
 return {kind:'indexeddb',
  insert:(book,pages)=>run('readwrite',s=>{
    s.add(pages,'text-'+book.id)
    return s.add(book,'meta-'+book.id)
  }),
  metadata:()=>run('readonly',s=>s.getAll(IDBKeyRange.bound('meta-','meta-\uffff'))),
  clear:()=>run('readwrite',s=>s.clear()),
  get:key=>run('readonly',s=>s.get(key)),
  put:(key,value)=>run('readwrite',s=>s.put(value,key)),
  remove:key=>run('readwrite',s=>s.delete(key))}
}
// Keep existing localStorage installations on their original backend.
function local(){
 return {kind:'localstorage',
  get:async key=>parseLocal(localStorage.getItem(FALLBACK+(key==='data'?'':'-'+key))),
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
function detached(lesson,chat){
 const fields={...lesson}
 delete fields.row
 delete fields.chat
 const r=chat.rows.find(r=>r.id===lesson.row)
 return {...fields,confirmed:!chat.movie&&r?.role==='me'&&r.spoken===lesson.source}
}
// lessons:true removes the tasks made from this conversation as well (asked when
// the person deletes a conversation); otherwise they keep their own phrase.
export function removeChat(db,chat,{lessons=false}={}){
 db.lessons=lessons?db.lessons.filter(l=>l.chat!==chat.id):db.lessons.map(l=>l.chat===chat.id?detached(l,chat):l)
 db.chats=db.chats.filter(c=>c!==chat)
}

// Session conversations never reach either backend, even on forced termination.
export function snapshot(data){
 if(data.retention!=='session')return data
 const chats=new Map(data.chats.map(c=>[c.id,c]))
 const lessons=data.lessons.map(l=>{
   const chat=chats.get(l.chat)
   return chat?detached(l,chat):l
 })
 return {...data,chats:[],lessons}
}
const MARKER='habla-storage', DIGEST='habla-v1-sha256'
const parseLocal=raw=>raw===null?undefined:JSON.parse(raw)
const locked=navigator.locks?'Habla уже открыта в другой вкладке. Закрой её и обнови эту страницу.':'Этот браузер не умеет безопасно сохранять данные. Обнови его или открой Habla в Safari или Chrome.'
const conflict='Обнаружены разные копии истории Habla. Сохрани обе копии перед восстановлением.'
let lease
function writer(){
 if(!globalThis.navigator?.locks?.request)return false
 return lease??=new Promise(resolve=>{
   navigator.locks.request('habla-writer',{ifAvailable:true},lock=>{
     resolve(!!lock)
     if(lock)return new Promise(()=>{}) // held until document destruction
   }).catch(()=>resolve(false))
 })
}
async function digest(raw){
 const hash=await crypto.subtle.digest('SHA-256',new TextEncoder().encode(raw))
 return Array.from(new Uint8Array(hash),b=>b.toString(16).padStart(2,'0')).join('')
}
const retained='Старая копия habla-v1 сохранена отдельно до ручной очистки. Совпадение данных не подтверждено.'
function matchesBackup(raw,data){
 try{
   const old=JSON.parse(raw)
   return old?.version===1&&JSON.stringify(complete(migrate(old)))===JSON.stringify(data)
 }catch{return false}
}
let opening=Promise.resolve()
// peek() waits for the latest load, so diagnostics never see an unopened store.
export function load(){opening=open();return opening}
async function open(){
 const readonly=(message,data=empty())=>result(data,{readOnly:true,message})
 try{
   const own=await writer()
   const marker=localStorage.getItem(MARKER)
   if(marker!==null&&!['localstorage','indexeddb'].includes(marker))return readonly(UNREADABLE)
   // Unmarked installations may have used IDB already. Never infer an empty
   // database from an open error, even if an older local copy is available.
   backend=marker==='localstorage'?local():await indexed()
   let stored=await backend.get('data')
   if(!marker&&localStorage.getItem(FALLBACK)!==null){
     if(stored!==undefined)return readonly(conflict,view(stored))
     backend=local();stored=await backend.get('data')
   }
   const legacy=localStorage.getItem(LEGACY)
   if(marker&&stored===undefined)return readonly(UNREADABLE)
   const source=stored===undefined?parseLocal(legacy):stored
   if(source===undefined){
     if(!own)return readonly(locked)
     const data=empty()
     await backend.put('data',data)
     localStorage.setItem(MARKER,backend.kind)
     return result(data)
   }
   if(source?.version>SCHEMA)return readonly(NEWER,view(source))
   const data=complete(migrate(source))
   if(!own)return readonly(locked,data)
   const migrating=stored===undefined||source.version<SCHEMA
   let retire=false
   if(legacy!==null){
     const hash=await digest(legacy)
     const known=localStorage.getItem(DIGEST)
     if(legacy!==localStorage.getItem(LEGACY))return readonly(retained,data)
     if(stored===undefined)localStorage.setItem(DIGEST,hash)
     else if(known!=='keep'){
       const verified=known!==null?known===hash:!marker&&(await backend.get('meta'))?.migratedFrom===LEGACY
       if(!verified)return readonly(retained,data)
       retire=!migrating&&matchesBackup(legacy,data)
       // A later edit must not turn an ambiguous copy into a cleanup candidate.
       if(!retire)localStorage.setItem(DIGEST,'keep')
     }
   }
   if(migrating){
     if(stored!==undefined)await backend.put('backup-v1',stored)
     await backend.put('data',snapshot(data))
   }else if(await backend.get('backup-v1')!==undefined)await backend.remove('backup-v1')
   localStorage.setItem(MARKER,backend.kind)
   if(retire&&localStorage.getItem(LEGACY)===legacy){
     localStorage.removeItem(LEGACY)
     localStorage.removeItem(DIGEST)
   }
   return result(data,{migrated:migrating,message:!migrating&&localStorage.getItem(LEGACY)!==null?retained:''})
 }catch{return readonly(UNREADABLE)}
}
let last=Promise.resolve()
export const settled=()=>last
export function save(data){
 if(readOnly||!backend)return Promise.reject(Error(status.message||'Только чтение'))
 try{
   const copy=snapshot(data)
   const write=backend.put('data',copy)
   last=write.catch(()=>{})
   return write
 }catch(e){return Promise.reject(e)}
}
let books
export function library(){
 return books??=indexed('habla-books').then(store=>{
   // era: an import that began before «erase everything» must not bring a book back.
   let era=0
   const writable=fn=>async(...a)=>{if(readOnly)throw Error('Только чтение. Изменения недоступны.');return fn(...a)}
   return {...store,era:()=>era,clear:()=>{era++;return store.clear()},insert:writable(store.insert),remove:writable(store.remove),
     // A second tab may read, but its place in the book is not saved.
     put:async(...a)=>readOnly?undefined:store.put(...a)}
 }).catch(e=>{books=null;throw e})
}
export async function wipe(){
 if(readOnly||!backend)throw Error(status.message||'Только чтение')
 await last
 if(globalThis.indexedDB)await (await library()).clear()
 await backend.put('data',empty())
 for(const key of ['meta','backup-v1'])await backend.remove(key)
 localStorage.removeItem(LEGACY);localStorage.removeItem(DIGEST);localStorage.removeItem('habla-theme');status.message=''
}
// For tests and diagnostics: the stored record, not the in-memory state.
export async function peek(){await opening.catch(()=>{});await last;return backend?.get('data')}
export async function persist(){
 try{return navigator.storage?.persist?await navigator.storage.persist():false}catch{return false}
}
