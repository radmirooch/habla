// Synthetic text and the local build only. Keep the main dictionary if a regional cache breaks.
const {chromium}=require('playwright'),assert=require('node:assert/strict'),env=require('./env.cjs')
;(async()=>{
 const browser=await chromium.launch({channel:'chrome'})
 try{
   const ctx=await browser.newContext({viewport:{width:393,height:852},isMobile:true,hasTouch:true})
   const p=await ctx.newPage()
   p.setDefaultTimeout(15000)
   const errors=[]
   p.on('pageerror',e=>errors.push(e.message))
   const act=a=>p.locator('[data-a="'+a+'"]:visible').last().click()
   const word=async w=>{
     await p.locator('article .word').filter({hasText:new RegExp('^'+w+'$')}).click()
     await p.waitForSelector('aside:not([hidden])')
     return p.locator('aside').innerText()
   }
   const choose=async id=>{
     await act('languages')
     await p.locator('[data-a=dialect][data-v="'+id+'"]').click()
     await p.waitForSelector('[data-a=dialect][data-v="'+id+'"].selected')
     await act('close')
   }
   await p.goto(env.URL)
   await p.waitForSelector('.token small')
   await p.evaluate(()=>navigator.serviceWorker.ready.then(()=>true))
   await act('books')
   await p.waitForSelector('#results')
   await p.locator('#library input[type=file]').setInputFiles({name:'Palabras.txt',mimeType:'text/plain',
     buffer:Buffer.from('los del al bien quiero había caminábamos razones plata piso computadora imprescindibles llevándome alcanzarla las puertas están abiertas por favor')})
   await p.waitForSelector('article')
   for(const [id,w,translation] of [['es-AR','plata','деньги · серебро'],['es-ES','piso','квартира'],['es-MX','computadora','компьютер']]){
     await choose(id)
     assert((await word(w)).includes(translation))
     for(const [key,value] of Object.entries({bien:'хорошо',quiero:'хочу',los:'артикль',las:'артикль',del:'de + el',al:'a + el',había:'было',caminábamos:'caminar',razones:'причины'})){
       assert((await word(key)).includes(value),id+' '+key)
     }
     console.log('PASS',id)
   }
   await word('alcanzarla')
   await p.waitForSelector('aside [data-do=packs]')
   await p.click('aside [data-do=packs]')
   await p.locator('[data-a=packGet][data-v="t:es"]').click()
   await p.waitForSelector('[data-a=packRemove][data-v="t:es"]',{timeout:60000})
   await act('close')
   // Keep the correct metadata but substitute an invalid optional payload.
   await p.evaluate(async()=>{
     const cache=await caches.open('habla-packs-1')
     const req=(await cache.keys()).find(r=>r.url.endsWith('/es-MX.json'))
     const original=await cache.match(req)
     await cache.put(req,new Response('{',{headers:original.headers}))
   })
   await ctx.setOffline(true)
   await p.reload()
   await act('books')
   await p.locator('[data-do=open]').first().click()
   assert((await word('había')).includes('было'))
   console.log('PASS damaged dialect leaves base intact')
   await word('por')
   await p.click('[data-do=selectPhrase]')
   assert((await word('favor')).includes('пожалуйста'))
   await word('las')
   await p.click('[data-do=selectPhrase]')
   await word('abiertas')
   await p.waitForSelector('aside #fallback:has-text("Машинный перевод")')
   const text=await p.locator('aside textarea').inputValue()
   console.log('local ES → RU',text)
   assert.match(text,/двер/i)
   await p.screenshot({path:env.shotPath('word-local')})
   await p.fill('aside textarea','двери открыты')
   await p.click('[data-do=save]')
   await p.waitForSelector('aside:has-text("В словарике")')
   assert.equal((await env.state(p)).words.find(w=>w.key==='las puertas están abiertas').meaning,'двери открыты')
   await word('alcanzarla')
   await p.waitForSelector('aside #fallback:has-text("Машинный перевод")')
   assert.match(await p.locator('aside textarea').inputValue(),/[а-яё]/i)
   await word('llevándome')
   assert((await word('razones')).includes('причины'))
   await p.waitForTimeout(500)
   assert.match(await p.locator('aside').innerText(),/причины/)
   assert.deepEqual(errors,[])
   console.log('PASS offline fallback, correction and late answer')
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
