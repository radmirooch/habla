// A new version waits: the banner offers «Обновить», data and packs stay.
// Edits sw.js of the served site (HABLA_SITE, default .build/web-r/site); rebuild afterwards.
const {chromium}=require('playwright'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),env=require('./env.cjs')
const sw=path.join(process.env.HABLA_SITE||'.build/web-r/site','sw.js')
;(async()=>{
 const b=await chromium.launch({channel:'chrome',headless:true})
 const original=fs.readFileSync(sw,'utf8')
 try{
 const p=await b.newPage({viewport:{width:390,height:844}})
 const errors=[];p.on('pageerror',e=>errors.push(e.message))
 await p.goto(env.URL)
 await p.evaluate(()=>navigator.serviceWorker.ready.then(()=>true))
 await p.waitForSelector('.token small')
 await p.locator('.speech [data-v="tenías"]').first().click()
 await p.locator('[data-a=saveWord]:visible').click()
 const before=await env.state(p)
 const shell=await p.evaluate(async()=>(await caches.keys()).filter(k=>k.startsWith('habla-shell-')))
 fs.writeFileSync(sw,original.replace(/const version='habla-shell-([^']+)'/,"const version='habla-shell-$1-next'"))
 await p.evaluate(async()=>{const r=await navigator.serviceWorker.getRegistration();await r.update()})
 await p.waitForSelector('#update:not([hidden])',{timeout:15000})
 assert.equal(await p.evaluate(async()=>!!(await navigator.serviceWorker.getRegistration()).waiting),true)
 // The bar must leave the main button and its neighbours free.
 assert(await p.evaluate(()=>document.querySelector('#update').getBoundingClientRect().bottom<=document.querySelector('.dock').getBoundingClientRect().top+1),'the update bar covers the main buttons')
 await Promise.all([p.waitForEvent('load',{timeout:15000}),p.locator('#update button').click()])
 await p.waitForSelector('.token small')
 const keys=await p.evaluate(async()=>(await caches.keys()).filter(k=>k.startsWith('habla-shell-')))
 assert.equal(keys.length,1);assert(keys[0].endsWith('-next'));assert.notDeepEqual(keys,shell)
 assert.deepEqual((await env.state(p)).words,before.words)
 assert.match(await p.evaluate(async()=>{const {status}=await import('./storage.js');return status.backend}),/indexeddb/)
 assert.deepEqual(errors,[])
 console.log('PASS · waiting worker, banner, skipWaiting on tap, reload, shell cache replaced, data kept')
 }finally{fs.writeFileSync(sw,original);await b.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
