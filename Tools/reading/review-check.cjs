const {chromium}=require('playwright'),assert=require('node:assert/strict')
;(async()=>{
const browser=await chromium.launch({headless:true,channel:'chrome'})
try{
 const p=await browser.newPage()
 p.setDefaultTimeout(4000)
 const errors=[]
 p.on('pageerror',e=>{errors.push(e.message);console.log(e.message)})
 p.on('request',r=>{if(r.url().startsWith('http'))errors.push('external')})
 const act=(a,v)=>p.locator('#speech [data-act="'+a+'"]'+(v==null?'':'[data-value="'+v+'"]')).first().click()
 const base=require('url').pathToFileURL(require('path').resolve('Habla Demo.html')).href
 for(const width of [1280,390,320]){
  await p.setViewportSize({width,height:800})
  await p.goto(base+'?w='+width+'#speech')
  const shot=async name=>{
    assert(await p.evaluate(()=>document.body.scrollWidth<=innerWidth),name+' overflow '+width)
    if(width!==390)await p.screenshot({path:'.build/reading/v'+name+width+'.png',fullPage:true})
  }
  await act('live')
  if(width===1280){
    await p.waitForFunction(()=>document.querySelector('#statusVoice')?.textContent==='Диалог завершён',null,{timeout:12000})
    await shot('live')
  }
  await act('finish')
  await act('listen','mine')
  await p.waitForFunction(()=>voice?.currentTime>0.1)
  await act('role','other');await act('step','1')
  assert.equal(await p.locator('[data-act=save]').count(),0)
  await act('step','0');await act('role','me');await act('actual','right');await act('step','1')
  assert.equal(await p.locator('[data-act=save]').count(),0)
  await act('step','0');await act('actual','wrong');await shot('who')
  await act('step','1');await act('answer','sabe');await act('answer','sé');await shot('grammar')
  await act('save');await act('listen','sample_slow');await p.waitForFunction(()=>voice?.currentTime>0.1)
  await act('stress','first');await act('stress','last');await shot('voice')
  await act('step','3');await act('practice','vos');await act('practice','correct');await act('favorite');await act('step','4')
  await act('day','1');await act('recall','sé');await shot('library')
  await act('remove');await act('resetAll')
  await p.click('[data-id=movie]')
  assert(await p.evaluate(()=>s.variant==='B'&&s.changes&&s.gloss==='group'))
  await p.click('[data-id=dialog]')
  assert(await p.evaluate(()=>s.variant==='A'&&s.changes&&s.gloss==='group'))
  await p.click('[data-id=speech]')
  assert(await p.isVisible('#speech'))
  console.log('PASS',width)
 }
 assert.deepEqual(errors,[])
}finally{await browser.close()}
})()
