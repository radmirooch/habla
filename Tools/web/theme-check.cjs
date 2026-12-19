// Light, dark or the device's choice. The choice survives a restart, is there
// before the first paint and never changes Cinema, which is always dark.
const {chromium}=require('playwright')
const assert=require('node:assert/strict')
const env=require('./env.cjs')
;(async()=>{
 const b=await chromium.launch({channel:'chrome',headless:true})
 try{
  const ctx=await b.newContext({viewport:{width:390,height:844},isMobile:true,hasTouch:true,colorScheme:'dark'})
  const p=await ctx.newPage();p.setDefaultTimeout(10000)
  const errors=[];p.on('pageerror',e=>errors.push(e.message))
  const act=a=>p.locator('[data-a="'+a+'"]:visible').last().click()
  const look=()=>p.evaluate(()=>[document.documentElement.classList.contains('dark')?'dark':'light',getComputedStyle(document.body).backgroundColor==='rgba(0, 0, 0, 0)'?getComputedStyle(document.documentElement).backgroundColor:getComputedStyle(document.body).backgroundColor,document.querySelector('meta[name=theme-color]').content])
  const choose=async v=>{await act('settings');await p.locator('[data-a=theme][data-v='+v+']').click();assert.equal(await p.locator('[data-a=theme].active').getAttribute('data-v'),v);await act('close')}
  const DARK=['dark','rgb(23, 33, 43)','#17212b'],LIGHT=['light','rgb(240, 244, 248)','#f0f4f8']
  const ready=()=>p.waitForSelector('.controls .primary:not([disabled])')
  await p.goto(env.URL);await ready()
  assert.deepEqual(await look(),DARK,'follows a dark device')
  await p.emulateMedia({colorScheme:'light'})
  await p.waitForFunction(()=>!document.documentElement.classList.contains('dark'))
  assert.deepEqual(await look(),LIGHT,'follows the device while open')
  await choose('dark');assert.deepEqual(await look(),DARK)
  // The app script is held back: the first paint must already be dark.
  let release;const held=new Promise(r=>release=r)
  await p.evaluate(()=>navigator.serviceWorker.ready.then(()=>true))
  const early=await ctx.newPage()
  await ctx.route('**/*',async r=>{if(r.request().url().endsWith('/app.js'))await held;await r.continue()})
  await early.emulateMedia({colorScheme:'light'})
  await early.goto(env.URL,{waitUntil:'commit'});await early.waitForSelector('#sheet',{state:'attached'})
  assert.equal(await early.evaluate(()=>document.documentElement.classList.contains('dark')),true,'dark before the app starts')
  release();await early.close();await ctx.unroute('**/*')
  await p.reload();await ready()
  assert.deepEqual(await look(),DARK,'kept after a restart')
  await p.emulateMedia({colorScheme:'dark'})
  await choose('light');assert.deepEqual(await look(),LIGHT,'the choice beats the device')
  await act('cinema')
  assert.deepEqual((await look()).slice(1),['rgb(9, 18, 29)','#09121d'],'Cinema is dark in the light theme')
  await act('talk');assert.deepEqual(await look(),LIGHT)
  assert.equal((await env.state(p)).theme,'light')
  p.on('dialog',d=>d.accept())
  await act('settings');await act('wipe');await p.waitForFunction(()=>document.documentElement.classList.contains('dark'),null,{timeout:5000}).catch(()=>{});await ready()
  assert.deepEqual(await look(),DARK,'erasing the data returns to the device theme')
  // A second tab is read-only. Its message must not cover any button.
  const second=await ctx.newPage();await second.goto(env.URL);await second.waitForSelector('#storage:not([hidden])')
  for(const to of ['dialog','words']){
    await second.locator('nav [data-a='+to+']').click()
    await second.locator('[data-a=settings]:visible').click({timeout:3000});await second.locator('#sheet [data-a=close]').first().click()
    assert(await second.evaluate(()=>document.querySelector('#app').firstElementChild.getBoundingClientRect().top>=0&&[...document.querySelectorAll('#app button,header button')].filter(b=>b.offsetParent&&b.getBoundingClientRect().height).every(b=>b.getBoundingClientRect().top>=document.querySelector('#storage').getBoundingClientRect().bottom)))
  }
  assert.deepEqual(errors,[])
  console.log('PASS · theme follows the device, choice kept, no light flash, Cinema dark, second tab usable')
 }finally{await b.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
