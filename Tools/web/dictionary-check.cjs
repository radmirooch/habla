// Install optional dictionaries from the local build. Cold start without a network.
const {chromium}=require('playwright'),assert=require('node:assert/strict'),env=require('./env.cjs')
;(async()=>{
 const browser=await chromium.launch({channel:'chrome'})
 try{
   const ctx=await browser.newContext({viewport:{width:393,height:852},isMobile:true,hasTouch:true})
   const p=await ctx.newPage(),errors=[]
   p.on('pageerror',e=>errors.push(e.message))
   const act=a=>p.locator('[data-a="'+a+'"]:visible').last().click()
   const settings=async()=>{await act('settings');await act('packs')}
   const choose=async lang=>{
     await act('languages')
     await p.click('[data-a=chooseLanguage][data-v="'+lang+'"]')
     await p.waitForFunction(l=>document.querySelector('#lang').textContent===l,lang.toUpperCase())
     if(await p.locator('#sheet[open]').count())await act('close')
   }
   await p.goto(env.URL)
   await p.evaluate(()=>navigator.serviceWorker.ready.then(()=>true))
   await p.waitForSelector('.token small')
   await settings()
   for(const lang of ['en','it','pt']){
     await p.click('[data-a=packGet][data-v="d:'+lang+'-ru"]')
     await p.waitForSelector('[data-a=packRemove][data-v="d:'+lang+'-ru"]')
   }
   await act('close')
   await ctx.setOffline(true)
   await p.reload()
   for(const [lang,sample,value] of [['es','escribirle','ему, ей'],['en','these','эти'],['it','dell’acqua','вода'],['pt','comprá-lo','купить']]){
     if(lang!=='es')await choose(lang)
     await act('books')
     await p.waitForSelector('#results')
     await p.locator('#library input[type=file]').setInputFiles({name:lang+'.txt',mimeType:'text/plain',buffer:Buffer.from(sample)})
     await p.click('article .word')
     await p.waitForSelector('aside:has-text("'+value+'")')
     console.log('PASS offline',lang,sample)
     await act('dialog')
   }
   // Simulate a just-updated shell with an older verified dictionary on disk.
   await p.evaluate(async()=>{
     const cache=await caches.open('habla-packs-1')
     const req=(await cache.keys()).find(r=>r.url.endsWith('/pt-ru.json'))
     const bytes=new TextEncoder().encode(JSON.stringify({exemplo:['exemplo','пример из прежнего словаря']}))
     const hash=await (await import('./packs.js')).sha256(bytes)
     await cache.put(req,new Response(bytes,{headers:{'X-Habla-Sha256':hash}}))
   })
   await p.reload()
   await p.waitForSelector('.speech[lang=pt]')
   await settings()
   const update=p.locator('[data-a=packGet][data-v="d:pt-ru"]')
   assert.match(await update.innerText(),/Обновить/)
   await act('close')
   await act('books')
   await p.waitForSelector('#results')
   await p.locator('#library input[type=file]').setInputFiles({name:'old.txt',mimeType:'text/plain',buffer:Buffer.from('exemplo')})
   await p.click('article .word')
   await p.waitForSelector('aside:has-text("пример из прежнего словаря")')
   await ctx.setOffline(false)
   await settings()
   await update.click()
   await update.waitFor({state:'detached'})
   assert.deepEqual(errors,[])
   console.log('PASS previous dictionary still readable offline, updated on request')
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
