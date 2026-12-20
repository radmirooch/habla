// Phrase translation on the device: the pack installs, the translated line has
// its room before it arrives, the original never moves, dialects and the card.
const {chromium}=require('playwright'),assert=require('node:assert/strict'),env=require('./env.cjs')
const ES=['Sí, claro.','Entonces nos encontramos mañana a las ocho en la puerta del restaurante, ¿te parece bien?','Nunca te dije que no quería ir.',
 'Aunque estuviera lloviendo muchísimo, igual salimos a caminar por el barrio con los chicos','No te hagas problema.']
;(async()=>{const b=await chromium.launch({channel:'chrome',headless:true});const bad=[]
const one=async([width,font,colorScheme],n)=>{
 const ctx=await b.newContext({viewport:{width,height:844},deviceScaleFactor:2,isMobile:true,hasTouch:true,colorScheme,serviceWorkers:'block'})
 const p=await ctx.newPage();p.setDefaultTimeout(45000);const errors=[];p.on('pageerror',e=>errors.push(e.message))
 await p.route('**/app.js',async r=>{const res=await r.fetch();await r.fulfill({response:res,body:(await res.text()).replace(/demo:\['Hola[^\]]*\]/,()=>'demo:'+JSON.stringify(ES)).replace('setTimeout(tick,350)','setTimeout(tick,140)')})})
 await p.route('**/storage.js',async r=>{const res=await r.fetch();await r.fulfill({response:res,body:(await res.text()).replace('font:21','font:'+font)})})
 const act=a=>p.locator('[data-a="'+a+'"]:visible').last().click()
 await p.goto(env.URL);await p.waitForSelector('.welcome .speech small')
 await act('languages');await p.locator('[data-a=dialect][data-v=es-AR]').click()
 await p.waitForSelector('[data-a=dialect][data-v=es-AR].selected');await act('close')
 await act('font');await p.check('[name=mode][value="По фразам"]')
 await p.locator('#phrasePack [data-a=packGet]').click();await p.waitForFunction(()=>!document.querySelector('#phrasePack [data-a=packGet]'))
 await act('close')
 // Watch every frame: same original text must keep its size and place.
 await p.evaluate(()=>{window.seen=new Map();window.moves=[];window.filled=0;const look=()=>{for(const el of document.querySelectorAll('#feed .speech')){const t=el.querySelector('.text'),r=t.getBoundingClientRect(),e=el.getBoundingClientRect(),now=[Math.round(e.height),Math.round(r.left),Math.round(r.height),t.innerText].join('|'),hint=el.querySelector('.phraseHint')
   const old=seen.get(el);if(old&&old.text===el.line&&old.sentence===el.sentence&&old.now!==now)moves.push([old.now,now]);if(old&&old.text===el.line&&old.sentence===el.sentence&&!old.hint&&hint?.textContent)filled++
   if(el.sentence&&!hint)moves.push(['no room reserved',el.line]);seen.set(el,{sentence:el.sentence,text:el.line,now,hint:hint?.textContent})}if(!window.stopLook)requestAnimationFrame(look)};look()})
 await act('demo')
 await p.waitForFunction(()=>/problema/.test(document.querySelector('#feed')?.innerText||'')&&!document.querySelector('#feed .draft')&&[...document.querySelectorAll('#feed .phraseHint')].every(x=>x.textContent))
 const r=await p.evaluate(()=>({moves,filled,rows:[...document.querySelectorAll('#feed .speech')].map(x=>{const t=x.querySelector('.phraseHint');return {es:x.sentence,ru:t?.textContent,cut:t&&t.scrollHeight>t.clientHeight+1,tight:t?.classList.contains('tight'),h:x.offsetHeight}})}))
 if(r.moves.length)bad.push([width,font,'moved',r.moves.slice(0,3)]);if(!r.filled)bad.push([width,font,'never filled later'])
 for(const x of r.rows)if(x.cut)bad.push([width,font,'cut',x.es,x.ru])
 assert.deepEqual(r.rows.filter(x=>x.ru).map(x=>x.es),[ES[0],ES[1].split(' ¿')[0],'¿te parece bien?',...ES.slice(2)])
 assert.notEqual(r.rows.find(x=>x.es==='¿te parece bien?').ru,'тебя устраивает')
 if(r.rows.at(-1).ru!=='не переживай')bad.push([width,font,'dialect ignored',r.rows.at(-1).ru])
 await p.evaluate(()=>document.querySelector('#toast').hidden=true);await p.screenshot({path:env.shotPath('phrase-'+width+'-'+font)})
 if(!n){for(const x of r.rows)console.log('  ',x.es,'→',x.ru)
  await p.locator('#feed [data-v=dije]').first().click();const card=await p.locator('#panel').innerText();assert.match(card,/Вся фраза/);await p.screenshot({path:env.shotPath('phrase-card')})
  await p.mouse.click(200,60);await p.waitForFunction(()=>!document.querySelector('#sheet').open);await p.waitForTimeout(60);assert.equal(await p.locator('[data-a=return]').isVisible(),false)
  await p.locator('#feed [data-v=dije]').first().click();await act('saveWord');assert.equal((await env.state(p)).words.find(w=>w.key==='dije').scheduled,true)}
 if(errors.length)bad.push(errors);console.log(width+'px '+font+' · lines filled after layout '+r.filled+' · moves '+r.moves.length);await ctx.close()}
try{
 // Two at a time: each engine takes about half a gigabyte.
 await Promise.all([one([390,21,'light'],0),one([320,21,'dark'],1)]);await Promise.all([one([390,34,'light'],2),one([430,17,'dark'],3)])
 assert.deepEqual(bad,[]);console.log('PASS · phrase pack, reserved line, original never moves, dialect wins, card with the whole phrase, one tap to save')
}finally{await b.close()}})().catch(e=>{console.error(e);process.exitCode=1})
