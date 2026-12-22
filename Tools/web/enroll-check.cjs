const {chromium}=require('playwright'),assert=require('node:assert/strict'),path=require('path'),env=require('./env.cjs')
;(async()=>{
const b=await chromium.launch({channel:'chrome',headless:true,args:['--use-fake-device-for-media-stream','--use-fake-ui-for-media-stream','--use-file-for-fake-audio-capture='+path.resolve(process.env.HABLA_OUT||'.build','voices/enroll.wav')]})
try{
 const p=await b.newPage({viewport:{width:390,height:844},isMobile:true,hasTouch:true})
 const errors=[]
 p.on('pageerror',e=>errors.push(e.message))
 p.setDefaultTimeout(9000)
 const act=a=>p.locator('[data-a="'+a+'"]:visible').last().click()
 await p.goto(env.URL)
 await p.evaluate(()=>navigator.serviceWorker.ready.then(()=>true))
 await act('settings');await act('voicePanel');await act('getVoice');await p.waitForSelector('#expVoice:checked',{timeout:30000});await act('retrain')
 await p.screenshot({path:env.shotPath('enroll')})
 await act('trainVoice')
 await p.waitForTimeout(850);await act('close')
 assert.equal(await p.evaluate(()=>localStorage['habla-owner-1']),undefined)
 await act('settings');await act('voicePanel');await act('retrain')
 for(let i=1;i<=6;i++){
   await act('trainVoice')
   await p.waitForFunction(()=>document.querySelector('[data-a=trainVoice]:enabled,#expVoice'),null,{timeout:22000})
   if(i<6)assert.equal(await p.evaluate(()=>localStorage['habla-owner-1']),undefined)
   console.log('Sample',i,await p.locator('#problem').innerText())
 }
 await p.waitForSelector('#expVoice:checked')
 assert.equal(await p.evaluate(()=>JSON.parse(localStorage['habla-owner-1']).length),256)
 await p.reload();await act('settings');await act('voicePanel');await p.waitForSelector('[data-a=forgetVoice]')
 await act('forgetVoice');await p.waitForFunction(()=>!localStorage['habla-owner-1']);assert(await p.isChecked('#expVoice'))
 p.once('dialog',d=>d.accept());await act('eraseVoice')
 await p.waitForFunction(()=>!localStorage['habla-owner-1'])
 assert.deepEqual(errors,[])
 console.log('PASS voice enrollment UI cancel, create, kept after reload, forgotten, deletion')
}finally{await b.close()}
})()
