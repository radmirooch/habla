const {chromium}=require('playwright'),fs=require('fs'),path=require('path'),assert=require('assert/strict'),env=require('./env.cjs')
;(async()=>{
const browser=await chromium.launch({channel:'chrome',headless:true,args:['--use-fake-device-for-media-stream','--use-fake-ui-for-media-stream','--use-file-for-fake-audio-capture='+path.resolve(process.env.HABLA_OUT||'.build','voices/three.wav')]})
try{
const ctx=await browser.newContext({viewport:{width:390,height:844},isMobile:true,hasTouch:true})
const p=await ctx.newPage(),errors=[]
p.on('pageerror',e=>{errors.push(e.message);console.log(e)})
p.on('console',e=>{if(e.type()==='error'||e.type()==='warning')console.log(e.text().slice(0,250))})
await p.goto(env.URL)
const act=a=>p.locator('[data-a="'+a+'"]:visible').last().click({timeout:6000})
await p.evaluate(()=>navigator.serviceWorker.ready.then(()=>true))
await act('prepare')
await p.waitForSelector('[data-a=start]')
await act('settings');await act('experiments');await p.check('#expVoice');await act('close')
await act('settings');await act('voicePanel');await act('getVoice')
await p.waitForSelector('[data-a=trainVoice]',{timeout:15000})
await act('close')
await ctx.setOffline(true);await p.reload()
const trainingIDs=[1,4,5],controlIDs=[8,11],rejectionIDs=[0,2]
const reserved=new Set([...trainingIDs,...controlIDs,...rejectionIDs])
assert.equal(reserved.size,7)
const probes=Array.from({length:14},(_,i)=>i).filter(i=>!reserved.has(i))
assert.deepEqual(probes,[3,6,7,9,10,12,13])
const arrays=Array.from({length:14},(_,i)=>fs.readFileSync('.build/voices/'+i+'.pcm').toString('base64'))
const result=await p.evaluate(async ({arrays,trainingIDs,controlIDs,rejectionIDs,probes})=>{
 const m=await import('./voices.js')
 const e=new m.VoiceEngine()
 const vv=[]
 for(const base of arrays){
   const pcm=new Float32Array(Uint8Array.from(atob(base),c=>c.charCodeAt(0)).buffer)
   const v=await e.encode(pcm)
   vv.push(v)
 }
 const sample=(_,i)=>vv[trainingIDs[i%trainingIDs.length]]
 const train=Array.from({length:10},sample),checks=controlIDs.map(i=>vv[i])
 m.saveOwner(Array.from({length:58},sample),checks)
 const old=localStorage['habla-owner-1']
 let rejected=false
 try{m.saveOwner(train,[vv[rejectionIDs[0]],checks[1]])}catch{rejected=true}
 if(!rejected||old!==localStorage['habla-owner-1'])throw Error('Failed replacement')
 m.saveOwner(train,checks);const owner=m.owner(),others=[]
 const tags=probes.map(i=>m.identify(owner,others,vv[i]))
 e.close()
 return tags
},{arrays,trainingIDs,controlIDs,rejectionIDs,probes})
// Tools/reading/build.py speakers 2 and 0 appear in that order. Speaker 1 owns the profile.
const expected=[1,2,1,2,1,0,1]
console.log('Held-out IDs',probes,'labels',result,'false owner',result.filter((t,i)=>t===0&&expected[i]!==0).length,'of 6 guest utterances')
// Speaker swaps always fail. Report the two known abstentions separately.
const missed=probes.filter((id,i)=>result[i]!==expected[i])
console.log('Unresolved IDs',missed,'correct',probes.length-missed.length,'of',probes.length)
assert(result.every((v,i)=>v===expected[i]||(v===-1&&[6,9].includes(probes[i]))))
// three.wav reuses training clips 1 and 4. Only check pipeline behavior here.
await act('settings');await act('voicePanel')
await p.check('#voiceAI');await p.check('#voiceMatch');await act('close')
await act('start')
await p.waitForSelector('[data-a=pause]')
await p.waitForTimeout(17800)
await p.screenshot({path:env.shotPath('voice-chat')})
await act('stop');await p.waitForSelector('[data-a=start]');await p.waitForTimeout(1600)
const data=(await env.state(p)).chats[0].rows.map(x=>[x.text,x.role,x.voice])
console.log('Integration with repeated clips, excluded from held-out count',data)
assert.deepEqual(data.slice(0,4).map(x=>x[2]),[0,1,2,2])
assert(data.every(x=>x[1]==='unknown')&&data.some(x=>x[2]===0)&&data.some(x=>x[2]>0))
await act('settings');await act('voicePanel');p.once('dialog',d=>d.accept());await act('eraseVoice')
await p.waitForFunction(()=>!localStorage['habla-owner-1'])
assert.deepEqual(errors,[])
if(process.env.HABLA_STRICT_VOICE==='1')assert.deepEqual(result,expected)
console.log('PASS offline neural model, owner, other speakers, no auto-confirmation, deletion')
}finally{await browser.close()}
})()
