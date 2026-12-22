// Boundary tests for a fresh ephemeral browser. No real microphone, history,
// external identity or provider key.
const {chromium}=require('playwright')
const assert=require('node:assert/strict')
const env=require('./env.cjs')
async function suite(){
 const browser=await chromium.launch({channel:'chrome',headless:true,args:['--use-fake-device-for-media-stream']})
 try{
 const ctx=await browser.newContext({viewport:{width:375,height:667},isMobile:true,hasTouch:true,permissions:[]})
 const p=await ctx.newPage()
 p.setDefaultTimeout(7500)
 const errors=[],external=[]
 p.on('pageerror',e=>errors.push(e.message))
 const origin=env.URL
 const act=a=>p.locator('[data-a="'+a+'"]:visible').last().click()
 const db=()=>env.state(p)
 const shot=name=>p.screenshot({path:env.shotPath('qa-'+name)})
 await ctx.route('**/*',r=>{if(r.request().url().startsWith(origin))return r.continue();external.push(r.request().url());return r.abort()})
 await p.goto(origin)
 await p.evaluate(()=>navigator.serviceWorker.ready.then(()=>true))
 await p.waitForSelector('.token small')
 await p.locator('.speech [data-v="cuenta"]').first().click()
 await act('chooseEnd')
 await shot('phrase')
 await p.locator('[data-a=endAt][data-v="0"]').first().click()
 assert.equal(await p.locator('#panel h2').innerText(),'me di cuenta')
 await act('saveWord')
 assert((await db()).words.some(w=>w.key==='me di cuenta'&&w.scheduled))
 await p.locator('.speech [data-v="tenías"]').first().click()
 await act('chooseEnd')
 await p.locator('[data-a=endAt][data-v="6"]').first().click()
 assert.equal(await p.locator('#panel h2').innerText(),'tenías razón')
 await act('close')
 console.log('PASS · select expression in both directions and enroll for review')
 // Upgrade caches without fetching the weights again, then remove both versions.
 const upgrade=await p.evaluate(async()=>{
   const mod=await import('./audio.js'),packs=await import('./packs.js')
   const catalog=await packs.loadCatalog(),build=await packs.loadBuild()
   const model=packs.catalogModel(catalog,'tinyasr-en-es-it-pt'),vad=packs.vadSpec(catalog),engine=packs.engineSpec(build)
   // Habla 0.14 kept verified weights in a flat cache at the site root.
   const old=await caches.open('habla-es-1')
   await old.put('en-es-it-pt.tzf',await fetch(model.url));await old.put('silero_vad.onnx',await fetch(vad.url))
   const calls=[],orig=window.fetch
   window.fetch=(...args)=>{calls.push(args[0]);return orig(...args)}
   try{
     const t=new mod.WorkerTiming()
     for(let i=0;i<20;i++){t.send(100);t.ack(110+i*10)}
     t.resetClock()
     t.send(1040);t.displayed(null,1100);t.displayed(.05,1150)
     if(t.starts.length)throw Error('Invalid start accepted')
     for(let i=0;i<101;i++)t.displayed(.01,1210+i)
     t.resetClock();t.displayed(0,8000)
     if(t.starts.length!==100||t.firstText(.5)!==250||t.firstText(.95)!==295)throw Error('Timing window')
     const status=[]
     await packs.download([engine,model,vad],msg=>status.push(msg))
     const active=(await Promise.all([engine,model,vad].map(packs.installed))).every(Boolean)
     await packs.removeAll()
     return {calls,progress:status.includes('Движок TinyASR · 100 %'),active,removed:!(await caches.has('habla-es-1'))&&!(await caches.has(packs.PACKS))&&!(await caches.has(packs.ENGINE)),median:t.percentile(.5),p95:t.percentile(.95)}
   }finally{window.fetch=orig}
 })
 assert.deepEqual(upgrade,{calls:['engine.wasm'],progress:true,active:true,removed:true,median:'100',p95:'190'})
 console.log('PASS · resume/upgrade cache, download progress, deletion, timing percentiles')
 // A real cancellation while VAD is pending should retain verified model
 // bytes but never activate an incomplete install. Corrupt retry must fail.
 await p.evaluate(()=>{
   const orig=window.fetch
   window.vadAttempts=0
   window.weightsRequests=0
   window.fetch=(name,init)=>{
     if(String(name).endsWith('en-es-it-pt.tzf'))window.weightsRequests++
     if(String(name).endsWith('silero_vad.onnx')){
       window.vadAttempts++
       if(window.vadAttempts===1)return new Promise((_,reject)=>init.signal.addEventListener('abort',()=>reject(init.signal.reason)))
       if(window.vadAttempts===2)return Promise.resolve(new Response(new Uint8Array(2204103)))
     }
     return orig(name,init)
   }
 })
 await act('prepare')
 await p.waitForFunction(()=>window.vadAttempts===1)
 await act('close')
 await p.waitForSelector('#sheet',{state:'hidden'})
 assert.equal(await p.locator('[data-a=start]').count(),0)
 await act('prepare')
 await p.getByText(/Файл повреждён/).waitFor()
 await act('prepare')
 await p.waitForSelector('[data-a=start]')
 assert.deepEqual(await p.evaluate(()=>[window.vadAttempts,window.weightsRequests]),[3,1])
 p.once('dialog',d=>d.accept())
 await act('settings');await act('packs')
 await p.locator('[data-a=packRemove][data-v^=m]').click()
 await p.waitForSelector('#panel [data-a=packGet][data-v^=m]')
 await act('close')
 console.log('PASS · cancelled, corrupt, retry, no repeat weights transfer and package deletion')
 await ctx.setOffline(true)
 await p.evaluate(async()=>{
   const {empty}=await import('./model.js'),storage=await import('./storage.js')
   const data=empty()
   data.chats.push({id:'long',movie:false,date:1700000000000,rows:Array.from({length:1800},(_,i)=>({id:'r'+i,role:i===1?'me':'unknown',text:i===42||i===1789?'¿Tomamos café?':'Frase número '+i+'.',spoken:i===1?'Yo ahora quiero café.':''}))})
   data.words.push({key:'café',meaning:'кофе',level:0,favorite:true,due:0,scheduled:true})
   await storage.save(data)
 })
 await p.reload()
 await act('latest')
 assert.equal(await p.locator('.historyRow').count(),36)
 assert(await p.locator('#row-1799').isVisible())
 await act('prevRows');await act('nextRows')
 await act('historyBack')
 await p.fill('#query','cafe')
 await act('openHistory')
 assert.equal(await p.locator('.highlight').getAttribute('id'),'row-1')
 await act('nextMatch')
 assert.equal(await p.locator('.highlight').getAttribute('id'),'row-42')
 await act('prevMatch');await act('prevMatch')
 assert.equal(await p.locator('.highlight').getAttribute('id'),'row-1789')
 await shot('matches')
 await act('historyBack');await p.getByText('Мои фразы',{exact:true}).click()
 await act('openHistory')
 assert.equal(await p.locator('.highlight').getAttribute('id'),'row-1')
 await act('words');await p.fill('#wordFilter','cafe')
 await p.selectOption('#subset',{label:'Мой словарик'})
 await shot('dictionary')
 await act('study');await act('cardOptions')
 await p.selectOption('#reverse',{label:'Русский'})
 await p.check('#written');await act('cardApply')
 await act('practice');await p.fill('#answer','cafe')
 await p.press('#answer','Enter')
 await p.getByText('Проверь знак ударения или диерезис').waitFor()
 await act('difficult')
 const due=(await db()).words[0].due
 await act('retry')
 await p.fill('#answer','café');await act('check')
 await p.getByText('Верно',{exact:true}).waitFor()
 await act('easy');await act('endPractice')
 assert.equal((await db()).words[0].due,due)
 console.log('PASS · 1800 lines, search, edited speech, page navigation, accents and free practice')
 // Giving a line to the other speaker withdraws the lesson made from it.
 const mine=async()=>{await act('history');await p.locator('[data-a=openHistory][data-v=long]').click();await p.locator('[data-a=editRow][data-v=r1]').click()}
 await mine();await act('custom');await p.fill('#correct','Ahora quiero un café.');await act('confirmCustom');await act('addLesson')
 assert.equal((await db()).lessons.length,1)
 await mine();await p.locator('[data-a=role][data-v=other]').click()
 assert.equal(await p.locator('#own').isVisible(),false)
 p.once('dialog',d=>d.accept());await act('mark')
 {const data=await db();assert.equal(data.lessons.length,0);assert.equal(data.chats.find(c=>c.id==='long').rows[1].role,'other')}
 await act('dialog');await act('manual');await p.fill('#manual','Yo no puede venir.')
 await act('addManual');await act('suggest');await act('addLesson')
 await act('lesson');await act('reveal');await act('next')
 await p.fill('#answer','puede');await act('check');await act('next')
 await act('endPractice')
 const record=(await db()).lessons[0]
 assert.equal(record.streak,0)
 assert(record.due>Date.now()+500000)
 // «С ИИ» appears only when the assistant is enabled. No request is sent here.
 assert.equal(await p.locator('[data-a=coach]').count(),0)
 await act('settings');await act('configure')
 await p.click('#ownServer summary');await p.locator('[data-a=aiPreset][data-v=custom]').click()
 await p.fill('#url','https://teacher.test/v1/chat/completions');await p.fill('#model','m')
 await act('connect')
 await act('study')
 await p.getByText('Правила',{exact:true}).click()
 await act('coach')
 const draft=await p.inputValue('#question')
 assert(!draft.includes(record.source)&&draft.includes('poder'))
 await act('history')
 await p.getByText('Yo no puede venir.',{exact:true}).click()
 await act('editRow');await act('suggest');await act('addLesson')
 assert.equal((await db()).lessons[0].due,record.due)
 await act('history')
 await p.getByText('Yo no puede venir.',{exact:true}).click()
 {const ok=d=>d.accept();p.on('dialog',ok);await act('removeChat');p.off('dialog',ok)}
 assert(!JSON.stringify(await db()).includes('Yo no puede venir.'))
 assert.deepEqual(errors,[]);assert.deepEqual(external,[])
 console.log('PASS · missed answer, 10-minute retry, context-free coaching, unchanged approval, linked deletion')
 }finally{await browser.close()}
}
suite().catch(e=>{console.error(e);process.exitCode=1})
