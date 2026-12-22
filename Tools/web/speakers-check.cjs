// Two synthetic voices take turns. No sample is recorded: one tap on «Это я»
// names a voice, and after consent the next conversation knows it at once.
// HABLA_VOICES=file.wav, alternating voices, the first one is the owner.
const {chromium}=require('playwright'),path=require('path'),assert=require('assert/strict'),env=require('./env.cjs')
;(async()=>{
const b=await chromium.launch({channel:'chrome',headless:true,args:['--use-fake-ui-for-media-stream','--use-fake-device-for-media-stream','--use-file-for-fake-audio-capture='+path.resolve(process.env.HABLA_VOICES)+'%noloop']})
try{
 const p=await(await b.newContext({viewport:{width:390,height:844},deviceScaleFactor:2,isMobile:true,hasTouch:true,serviceWorkers:'block'})).newPage(),errors=[]
 p.on('pageerror',e=>errors.push(e.message));p.setDefaultTimeout(20000)
 const act=a=>p.locator('[data-a="'+a+'"]:visible').last().click()
 await p.goto(env.URL);await act('prepare');await p.waitForSelector('[data-a=start]')
 await act('settings');await act('voicePanel');await p.screenshot({path:env.shotPath('speakers-intro')});await act('getVoice');await p.waitForSelector('#expVoice:checked')
 await p.screenshot({path:env.shotPath('speakers-panel')});await act('close')
 const feed=()=>p.evaluate(()=>[...document.querySelectorAll('#feed .speech')].map(e=>[e.dataset.voice,e.querySelector('.author')?.textContent||'+',e.line]))
 await act('start');await p.waitForFunction(()=>new Set([...document.querySelectorAll('#feed .speech')].map(e=>e.dataset.voice).filter(v=>v>0)).size>1)
 await p.waitForTimeout(6000);console.log('before',await feed())
 await p.locator('#feed .author').filter({hasText:'Собеседник 1'}).first().click();await p.screenshot({path:env.shotPath('speakers-who')});await p.locator('#panel [data-a=pinVoice]').first().click()
 await p.waitForSelector('[data-a=keepVoice]');await act('keepVoice');await p.waitForTimeout(9000)
 const after=await feed();console.log('after',after);await p.screenshot({path:env.shotPath('speakers-live')})
 assert(after.some(x=>x[1]==='Я')&&after.some(x=>x[1]==='Собеседник'))
 await act('stop');await p.waitForSelector('[data-a=start]');await p.waitForFunction(()=>localStorage['habla-owner-1'])
 const rows=(await env.state(p)).chats[0].rows;assert(rows.every(x=>x.role==='unknown'),'a guess never becomes a confirmed author')
 await p.reload();await p.waitForSelector('[data-a=start]');await act('start')
 await p.waitForFunction(()=>[...document.querySelectorAll('#feed .author')].some(x=>x.textContent==='Я')&&[...document.querySelectorAll('#feed .author')].some(x=>x.textContent.startsWith('Собеседник')))
 console.log('next conversation',await feed());assert.deepEqual(errors,[])
 console.log('PASS voices without a sample, one tap, consent, remembered')
}finally{await b.close()}})().catch(e=>{console.error(e);process.exitCode=1})
