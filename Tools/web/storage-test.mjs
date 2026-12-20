// Synthetic stores only. Each module instance represents a separate document.
import assert from 'node:assert/strict'
const values=new Map(),records=new Map()
let owner=true,online=true,serial=0
Object.defineProperty(globalThis,'navigator',{value:{locks:{request:async(name,options,run)=>{
 assert.equal(name,'habla-writer')
 assert(options.ifAvailable)
 return run(owner?{}:null)
}}},configurable:true})
globalThis.localStorage={
 getItem:k=>values.get(k)??null,setItem:(k,v)=>values.set(k,v),removeItem:k=>values.delete(k)
}
globalThis.indexedDB={open(){
 if(!online)throw Error('unavailable')
 const open={result:{transaction(){
   const tx={objectStore:()=>({
     // Deliver the result after transaction completion, like a large read.
     get:k=>{
       const req={}
       queueMicrotask(()=>queueMicrotask(()=>{
         req.result=structuredClone(records.get(k))
         req.onsuccess()
       }))
       return req
     },
     put:(v,k)=>{records.set(k,structuredClone(v))},
     delete:k=>{records.delete(k)}
   })}
   queueMicrotask(()=>tx.oncomplete())
   return tx
 }}}
 queueMicrotask(()=>open.onsuccess())
 return open
}}
async function page(){
 const storage=await import('../../Web/storage.js?doc='+serial++)
 const data=await storage.load()
 return {storage,data}
}
const v1=JSON.stringify({version:1,words:[],lessons:[],chats:[{id:'a',date:1,rows:[]}]})
values.set('habla-v1',v1)
const first=await page()
assert.equal(first.storage.status.migrated,true)
assert.equal(values.get('habla-v1'),v1)
assert.equal(values.get('habla-storage'),'indexeddb')
owner=false
const second=await page()
assert(second.storage.status.readOnly)
assert.equal(second.data.chats.length,1)
await assert.rejects(second.storage.save(second.data))
await assert.rejects(second.storage.wipe())
assert.equal(values.get('habla-v1'),v1)
owner=true
online=false
values.set('habla-v2',JSON.stringify({...first.data,language:'it'}))
const outage=await page()
assert(outage.storage.status.readOnly)
assert.notEqual(outage.data.language,'it')
online=true
values.delete('habla-v2')
const restored=await page()
assert(!restored.storage.status.readOnly)
assert(!values.has('habla-v1'))
values.set('habla-v1',v1)
assert((await page()).storage.status.readOnly)
assert.equal(values.get('habla-v1'),v1)
values.delete('habla-v1')
for(const patch of [{words:{}},{chats:undefined},{lessons:null},{packs:{models:3}},{version:99}]){
 const bad={...first.data,...patch}
 records.set('data',bad)
 const doc=await page()
 assert(doc.storage.status.readOnly)
 await assert.rejects(doc.storage.save(first.data))
 assert.deepEqual(records.get('data'),bad)
}
records.clear();values.clear()
values.set('habla-v1',v1)
const migrated=await page()
migrated.storage.removeChat(migrated.data,migrated.data.chats[0])
await migrated.storage.save(migrated.data)
assert.equal(values.get('habla-v1'),v1)
assert.equal(records.get('data').chats.length,0)
assert.match((await page()).storage.status.message,/habla-v1/)
assert.equal(values.get('habla-v1'),v1)
values.delete('habla-v1-sha256')
values.delete('habla-storage')
records.set('meta',{migratedFrom:'habla-v1'})
const changed=first.storage.migrate(JSON.parse(v1))
changed.chats[0].rows.push({id:'r',text:'otra frase'})
records.set('data',changed)
assert.match((await page()).storage.status.message,/habla-v1/)
assert.equal(values.get('habla-v1'),v1)
records.set('data',first.data)
assert.equal((await page()).storage.status.readOnly,false)
assert.equal(values.get('habla-v1'),v1)
// Separate older installation with matching content and no digest.
values.delete('habla-storage')
values.delete('habla-v1-sha256')
await page()
assert(!values.has('habla-v1'))
console.log('PASS · storage marker, outage, single writer, corrupt/newer schema, backup and rollback')
