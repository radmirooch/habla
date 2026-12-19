// Learning language: English from the shared model, its own dictionary pack,
// a custom dictionary and the language tag on saved data. Synthetic audio:
// HABLA_EN_WAV (default .build/web-r/en-test.wav, made with `say` + afconvert).
const {chromium}=require('playwright'),assert=require('node:assert/strict'),path=require('node:path'),env=require('./env.cjs')
const wav=path.resolve(process.env.HABLA_EN_WAV||'.build/web-r/en-test.wav')
;(async()=>{
 const b=await chromium.launch({channel:'chrome',headless:true,args:['--use-fake-ui-for-media-stream','--use-fake-device-for-media-stream','--use-file-for-fake-audio-capture='+wav]})
 try{
 const ctx=await b.newContext({viewport:{width:390,height:844},isMobile:true,hasTouch:true})
 const p=await ctx.newPage(),errors=[]
 p.on('pageerror',e=>errors.push(e.message))
 p.setDefaultTimeout(10000)
 const act=a=>p.locator('[data-a="'+a+'"]:visible').last().click()
 await p.goto(env.URL)
 await p.evaluate(()=>navigator.serviceWorker.ready.then(()=>true))
 await p.waitForSelector('.token small')
 // Switching language never opens the microphone.
 await p.evaluate(()=>{window.media=0;const g=navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);navigator.mediaDevices.getUserMedia=c=>{window.media++;return g(c)}})
 const choose=async code=>{await act('languages');await p.locator('[data-a=chooseLanguage][data-v='+code+']').click()}
 await choose('en')
 // A language that needs files offers them at once, with the total size.
 assert.match(await p.locator('#panel').innerText(),/Скачать · \d+/)
 await act('close')
 await p.waitForFunction(()=>document.querySelector('#lang')?.textContent==='EN → RU')
 assert.equal(await p.evaluate(()=>window.media),0)
 assert.equal(await p.locator('[data-a=say]').count(),0,'phrasebook is Spanish only')
 // The English dictionary is a separate pack: size shown, then downloaded.
 await act('settings');await act('packs')
 const panel=await p.locator('#panel').innerText()
 assert.match(panel,/Английский → русский/);assert.match(panel,/встроен в приложение/)
 await p.locator('[data-a=packGet][data-v="d:en-ru"]').click()
 await p.waitForSelector('[data-a=packRemove][data-v="d:en-ru"]',{timeout:30000})
 await act('close')
 await p.waitForSelector('.speech[lang=en] .token small')
 await p.locator('.speech [data-v="realized"]').first().click()
 const card=await p.locator('#panel').innerText()
 console.log('Lookup',card.split('\n').filter(Boolean).slice(0,3).join(' | '))
 assert.match(card,/EN → RU|Начальная форма/)
 await act('close')
 // The shared model: download once, recognise English.
 await act('prepare')
 await p.waitForSelector('[data-a=start]',{timeout:40000})
 await act('start')
 await p.waitForSelector('#feed .speech',{timeout:20000})
 await p.waitForTimeout(6000)
 const live=await p.locator('#feed').innerText()
 console.log('English live',live.replace(/\s+/g,' ').slice(0,160))
 await act('stop');await p.waitForSelector('[data-a=start]',{timeout:15000})
 assert.match(live.toLowerCase(),/hello|morning|right|coffee/)
 const st=await env.state(p)
 assert.equal(st.language,'en');assert.equal(st.chats[0].lang,'en')
 // Spanish history stays apart; switching back hides the English chat.
 await choose('es')
 await act('history')
 assert(!(await p.locator('main').innerText()).toLowerCase().includes('coffee'))
 // A custom dictionary for a new language, and a malformed one.
 await act('settings');await act('packs')
 await p.setInputFiles('#dictFile',{name:'bad.json',mimeType:'application/json',buffer:Buffer.from('{"habla_dictionary":1,"from":"fr","to":"ru","entries":{"a":"b"}}')})
 await p.getByText(/Словарь не подходит/).waitFor()
 await p.setInputFiles('#dictFile',{name:'fr.json',mimeType:'application/json',buffer:Buffer.from(JSON.stringify({habla_dictionary:1,from:'fr',to:'ru',name:'Тест FR',license:'CC0',entries:{bonjour:['bonjour','здравствуйте']}}))})
 await p.waitForSelector('[data-a=userRemove]')
 await act('close')
 await act('dialog')
 await act('languages');assert.match(await p.locator('[data-a=chooseLanguage][data-v=fr]').innerText(),/Нет модели речи/);await act('close')
 assert.equal((await env.state(p)).packs.dictionaries[0].from,'fr')
 await act('settings');await act('packs')
 p.once('dialog',d=>d.accept());await act('userRemove')
 await p.waitForFunction(()=>!document.querySelector('[data-a=userRemove]'))
 assert.equal((await env.state(p)).packs.dictionaries.length,0)
 assert.deepEqual(errors,[])
 console.log('PASS · language switch without microphone, en dictionary pack, en recognition (synthetic), lang tags, custom dictionary import/reject/remove')
 }finally{await b.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
