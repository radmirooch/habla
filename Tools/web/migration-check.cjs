// Habla 0.14 data (localStorage 'habla-v1') opens in schema 2 with lang 'es'.
// The old key stays untouched as a backup. A newer schema is read-only.
const {chromium}=require('playwright'),assert=require('node:assert/strict'),env=require('./env.cjs')
;(async()=>{
 const b=await chromium.launch({channel:'chrome',headless:true})
 try{
 const ctx=await b.newContext({viewport:{width:390,height:844}})
 const p=await ctx.newPage()
 const errors=[];p.on('pageerror',e=>errors.push(e.message))
 p.setDefaultTimeout(8000)
 const act=a=>p.locator('[data-a="'+a+'"]:visible').last().click()
 const v1={version:1,words:[{key:'tenías',lemma:'tener',meaning:'ты имел',level:2,due:0,favorite:true,scheduled:true,hits:3}],
  chats:[{id:'c1',date:Date.now()-3600e3,movie:false,rows:[{id:'r1',role:'me',text:'Yo no sabe.',spoken:'Yo no sabe.'},{id:'r2',role:'unknown',text:'Hola, buenos días.'}]}],
  lessons:[{id:'l1',row:'r1',chat:'c1',topic:'Saber',source:'Yo no sabe.',correction:'Yo no sé.',note:'sé',questions:[['Yo no ___.','sé']],due:0}],
  mode:'Под словами',timing:false,font:23,ai:null}
 const raw=JSON.stringify(v1)
 await p.goto(env.URL)
 await p.evaluate(async raw=>{
   await new Promise(r=>{const d=indexedDB.deleteDatabase('habla');d.onsuccess=d.onerror=d.onblocked=r})
   localStorage.clear();localStorage.setItem('habla-v1',raw)
 },raw)
 // A fresh page: the app must not have an open IndexedDB connection while deleting.
 const q=await ctx.newPage()
 q.on('pageerror',e=>errors.push(e.message))
 await p.close()
 await q.goto(env.URL)
 await q.waitForSelector('[data-a=start],[data-a=prepare]')
 const stored=await env.state(q)
 assert.equal(stored.version,2)
 assert.equal(stored.language,'es')
 assert.deepEqual(stored.words.map(w=>[w.key,w.lang,w.level,w.favorite]),[['tenías','es',2,true]])
 assert.deepEqual(stored.chats.map(c=>[c.id,c.lang,c.rows.length]),[['c1','es',2]])
 assert.deepEqual(stored.lessons.map(l=>[l.id,l.lang]),[['l1','es']])
 assert.equal(stored.font,23)
 // The v1 copy survives the migrating load and is retired by the next one, once
 // it matches the stored data (deleted chats must not survive in it).
 const legacy=()=>q.evaluate(()=>localStorage.getItem('habla-v1'))
 if(await q.evaluate(async()=>(await import('./storage.js')).status.migrated))assert.equal(await legacy(),raw,'legacy copy must survive the migrating load')
 await q.reload();await q.waitForSelector('[data-a=start],[data-a=prepare]');await env.state(q)
 assert.equal(await legacy(),null,'verified legacy copy is retired on the next load')
 const qa=a=>q.locator('[data-a="'+a+'"]:visible').last().click()
 await qa('history');assert((await q.locator('main').innerText()).includes('Yo no sabe.'))
 await qa('words');assert((await q.locator('main').innerText()).includes('tenías'))
 await qa('study');await q.getByText('Правила',{exact:true}).click()
 assert((await q.locator('main').innerText()).includes('Yo no sé.'))
 console.log('PASS · v1 → v2: words, chats, lessons, settings with lang es; habla-v1 retired after the next load')
 // A record from a newer Habla is shown read-only and never overwritten.
 await q.evaluate(async()=>{
   const s=await import('./storage.js'),d=await s.peek()
   await s.save({...d,version:99,future:{x:1}})
 })
 await q.reload()
 await q.waitForSelector('#storage:not([hidden])')
 assert.match(await q.locator('#storage').innerText(),/более новой версией/)
 await qa('words');assert((await q.locator('main').innerText()).includes('tenías'))
 await q.locator('[data-a=lookup]').first().click()
 await q.locator('[data-a=star]').click()
 const after=await q.evaluate(async()=>(await import('./storage.js')).peek())
 assert.equal(after.version,99);assert.deepEqual(after.future,{x:1});assert.equal(after.words[0].favorite,true)
 console.log('PASS · newer schema: read-only banner, data kept, no write')
 assert.deepEqual(errors,[])
 }finally{await b.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
