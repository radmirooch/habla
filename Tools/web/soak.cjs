// Run against a clean Chromium profile, a synthetic repeating WAV and no network.
const {chromium}=require('playwright')
const assert=require('node:assert/strict')
const fs=require('node:fs'),path=require('node:path')
const count=Number(process.argv[2]||10)
const stopOffset=Number(process.argv[3]||0)
assert(Number.isInteger(stopOffset)&&stopOffset>=0&&stopOffset<6000)
assert(Number.isInteger(count)&&count>0&&count<=600)
const input=fs.readFileSync('.build/phone-test.wav')
const start=input.indexOf('data')+8, length=input.readUInt32LE(start-4)
const wav=Buffer.alloc(44+192000)
wav.write('RIFF');wav.writeUInt32LE(wav.length-8,4);wav.write('WAVEfmt ',8)
wav.writeUInt32LE(16,16);wav.writeUInt16LE(1,20);wav.writeUInt16LE(1,22)
wav.writeUInt32LE(16000,24);wav.writeUInt32LE(32000,28);wav.writeUInt16LE(2,32);wav.writeUInt16LE(16,34)
wav.write('data',36);wav.writeUInt32LE(wav.length-44,40);input.copy(wav,44,start,start+length)
const dir=process.env.HABLA_OUT||'.build'
fs.mkdirSync(dir,{recursive:true})
const file=path.resolve(dir,'synthetic-cycle.wav')
fs.writeFileSync(file,wav)
async function run(){
 const browser=await chromium.launch({channel:'chrome',headless:true,args:['--use-fake-ui-for-media-stream','--use-fake-device-for-media-stream','--use-file-for-fake-audio-capture='+file]})
 try{
 const ctx=await browser.newContext({viewport:{width:390,height:844},isMobile:true,hasTouch:true})
 const page=await ctx.newPage()
 page.on('pageerror',e=>console.error(e))
 await page.goto(require('./env.cjs').URL)
 await page.evaluate(()=>navigator.serviceWorker.ready.then(()=>true))
 await page.click('[data-a=prepare]')
 await page.waitForSelector('[data-a=start]')
 await ctx.setOffline(true);await page.reload()
 await page.waitForSelector('[data-a=start]')
 await page.evaluate(()=>{
   window.bench={start:performance.now(),drafts:0,peak:0,previous:0,started:[],committed:[],last:null}
   new MutationObserver(()=>{
      const b=window.bench, f=document.querySelector('#feed')
      if(!f)return
      const draft=f.querySelector('.draft')
      if(draft&&!b.last){b.drafts++;b.started.push(performance.now()-b.start)}
      if(!draft&&b.last)b.committed.push(performance.now()-b.start)
      b.last=!!draft;b.peak=Math.max(b.peak,f.children.length)
   }).observe(document.querySelector('main'),{subtree:true,childList:true,attributes:true,attributeFilter:['class']})
 })
 await page.click('[data-a=start]')
 await page.waitForSelector('[data-a=pause]')
 const startTime=Date.now()
 const readyOffset=await page.evaluate(()=>performance.now()-window.bench.start)
 let atStop
 console.log('Start',new Date(),count,'cycles')
 for(let i=0;i<count;){
   const next=Math.min(count,i===0?1:i+10)
   await page.waitForTimeout(Math.max(1,startTime+6000*next-Date.now()))
   const s=await page.evaluate(async()=>{
     const rows=(await (await import('./storage.js')).peek())?.chats?.[0]?.rows||[]
     const b=window.bench
     const visible=[...document.querySelectorAll('#feed .speech:not(.draft)')].map(e=>Array.from(e.querySelectorAll('button'),b=>b.textContent).join(' '))
     const matches=JSON.stringify(rows.slice(-60).map(x=>x.text))===JSON.stringify(visible)
     return {matches,running:!!document.querySelector('[data-a=pause]'),rows:rows.length,hits:rows.filter(x=>x.text.includes('tenías razón')).length,peak:b.peak,
       drafts:b.drafts,confirmed:b.committed.length,heap:Math.round(performance.memory.usedJSHeapSize/1048576),last:b.committed.at(-1)}
   })
   atStop=s.rows
   console.log(JSON.stringify({cycle:next,...s}))
   assert(s.running&&s.matches&&s.peak<=80&&s.hits>=next-2)
   i=next
 }
 if(stopOffset)await page.waitForTimeout(stopOffset)
 await page.click('[data-a=stop]')
 await page.waitForSelector('[data-a=start]')
 const report=await page.evaluate(async()=>({...window.bench,stored:(await (await import('./storage.js')).peek()).chats[0].rows.length}))
 Object.assign(report,{readyOffset,atStop,stopOffset})
 if(report.stored>atStop){
   // Only the synthetic test profile is in scope here.
   const tail=await page.evaluate(async n=>(await (await import('./storage.js')).peek()).chats[0].rows.slice(n).map(x=>x.text),atStop)
   console.log('Synthetic tail after stop',tail)
 }
 const out=path.join(dir,'soak-'+count+(stopOffset?'-offset'+stopOffset:'')+'.json')
 fs.writeFileSync(out,JSON.stringify(report))
 await page.locator('[data-a=settings]:visible').click()
 await page.locator('#about>summary').click();await page.getByText('Скорость обработки').click()
 report.stats=await page.locator('#panel details details').innerText()
 console.log(report.stats)
 assert(report.stats.includes('До первого текста'))
 fs.writeFileSync(out,JSON.stringify(report))
 console.log('Done',new Date(),report.stored,report.peak)
 }finally{await browser.close()}
}
run().catch(e=>{console.error(e);process.exitCode=1})
