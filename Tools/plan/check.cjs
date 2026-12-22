const {chromium}=require('playwright'),assert=require('assert/strict'),path=require('path')
;(async()=>{
const b=await chromium.launch({channel:'chrome',headless:true})
try{
 const p=await b.newPage()
 const errors=[];p.on('pageerror',e=>errors.push(e.message))
 p.setDefaultTimeout(3500)
 for(const width of [1350,390,320]){
 await p.setViewportSize({width,height:900})
 await p.goto(require('url').pathToFileURL(path.resolve('docs/index.html')).href)
 assert.equal(await p.locator('.level').count(),10)
 await p.click('[data-mark="0"]')
 await p.reload()
 assert.equal(await p.locator('.gold').count(),1)
 await p.click('[data-mark="0"]')
 await p.reload()
 assert.equal(await p.locator('.gold').count(),0)
 assert.deepEqual(await p.locator('.totals b').allTextContents(),['23','9','16','2','11'])
 await p.click('[data-state="t"]')
 assert.equal(await p.locator('.level').count(),3)
 await p.click('[data-state="t"]')
 await p.reload()
 await p.screenshot({path:path.join(process.env.PLAN_SCREENSHOT_DIR||'.build/voices','plan'+width+'.png'),fullPage:true})
 for(let i=0;i<10;i++){
   if(width>935)await p.click('[data-step="'+i+'"]')
   else await p.selectOption('#steps',String(i))
   await p.locator('summary').first().click()
   assert(await p.evaluate(()=>document.body.scrollWidth<=innerWidth))
 }
 for(const type of ['0','1','2']){
  await p.click('.platform [data-p="'+type+'"]')
  for(const k of ['x','-','+','t','~','d',''])await p.selectOption('#filter',k)
 }
 await p.click('#releases')
 assert.equal(await p.locator('.version').count(),26)
 await p.click('#map')
 console.log('PASS',width)
 }
 assert.deepEqual(errors,[])
}finally{await b.close()}
})()
