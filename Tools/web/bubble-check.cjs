// How readable are the bubbles? Real speech-like lines in the real app, on
// several phones and text sizes. HABLA_REPORT=1 prints numbers without failing.
const {chromium}=require('playwright')
const assert=require('node:assert/strict')
const env=require('./env.cjs')
const ES=['Mirá, la verdad es que yo no me había dado cuenta de que ustedes ya habían llegado a casa',
 'Entonces nos encontramos mañana a las ocho en la puerta del restaurante, ¿te parece bien?',
 'Sí, claro.','Me di cuenta de que tenías razón.',
 'Aunque estuviera lloviendo muchísimo, igual salimos a caminar por el barrio con los chicos',
 'Desafortunadamente el departamento todavía no está completamente terminado']
const cases=[[320,21],[375,21],[390,21],[430,21],[390,28],[390,34],[390,17]]
const report=process.env.HABLA_REPORT==='1'
;(async()=>{
 const b=await chromium.launch({channel:'chrome',headless:true})
 const bad=[]
 try{
  await Promise.all(cases.map(async([width,font])=>{
   const pace=width===390&&font===21?45:4
   const ctx=await b.newContext({viewport:{width,height:844},deviceScaleFactor:2,isMobile:true,hasTouch:true,serviceWorkers:'block',colorScheme:font===34?'dark':'light'})
   const p=await ctx.newPage();p.setDefaultTimeout(20000)
   const errors=[];p.on('pageerror',e=>errors.push(e.message))
   await p.route('**/app.js',async r=>{
     const res=await r.fetch();let s=await res.text()
     s=s.replace(/demo:\['Hola[^\]]*\]/,()=>'demo:'+JSON.stringify(ES)).replace('setTimeout(tick,350)','setTimeout(tick,'+pace+')').replace('setTimeout(tick,750)','setTimeout(tick,'+pace+')')
     await r.fulfill({response:res,body:s})
   })
   await p.route('**/storage.js',async r=>{const res=await r.fetch();await r.fulfill({response:res,body:(await res.text()).replace('font:21','font:'+font)})})
   const mode=async value=>{await p.locator('[data-a=font]').click();await p.check('[name=mode][value="'+value+'"]');await p.evaluate(()=>document.querySelector('#sheet').close())}
   await p.goto(env.URL);await p.waitForSelector('[data-a=demo]')
   await p.waitForFunction(()=>document.querySelector('.welcome .speech small'))
   await p.locator('[data-a=demo]').click()
   // A tap opens the card while speech goes on. Nothing said meanwhile is lost.
   if(pace>4){
     await p.locator('#feed [data-v=cuenta]').first().click()
     await p.waitForSelector('#panel .definition')
     const held=await p.locator('#feed').innerText()
     await p.waitForTimeout(900)
     if(await p.locator('#feed').innerText()!==held)bad.push('the feed moved under an open card')
     await p.locator('#panel [data-a=close]').first().click()
     await p.waitForTimeout(50)
     await p.waitForFunction(t=>document.querySelector('#feed').innerText.includes(t)&&!document.querySelector('#feed .draft'),'terminado')
     const said=await p.evaluate(()=>[...document.querySelectorAll('#feed button[data-a=lookup]')].map(b=>b.textContent).join(' '))
     if(said!==ES.join(' '))bad.push('words were lost while the card was open: '+said)
   }
   await p.waitForFunction(t=>document.querySelector('#feed')?.innerText.replace(/\s+/g,' ').includes(t)&&!document.querySelector('#feed .draft'),'terminado')
   const rows=await p.evaluate(()=>[...document.querySelectorAll('#feed .speech')].map(el=>{
     const words=[...el.querySelectorAll('button[data-a=lookup]')],tops=[...new Set(words.flatMap(w=>[...w.getClientRects()].map(r=>Math.round(r.top/6))))]
     const st=getComputedStyle(el),box=el.getBoundingClientRect(),inner=el.clientWidth-parseFloat(st.paddingLeft)-parseFloat(st.paddingRight)
     const plain=document.createElement('div');plain.textContent=words.map(w=>w.textContent).join(' ')
     plain.style.cssText='position:absolute;visibility:hidden;width:'+(inner-3)+'px;font:'+getComputedStyle(words[0]).font+';letter-spacing:'+getComputedStyle(words[0]).letterSpacing
     document.body.append(plain);const ideal=Math.round(plain.getBoundingClientRect().height/parseFloat(getComputedStyle(plain).lineHeight)||0)
     const rr=document.createRange();rr.selectNodeContents(plain);const need=new Set([...rr.getClientRects()].map(r=>Math.round(r.top))).size;plain.remove()
     const rects=words.map(w=>w.getClientRects()[0]);let gap=0
     for(let i=1;i<rects.length;i++)if(Math.abs(rects[i].top-rects[i-1].top)<6)gap=Math.max(gap,rects[i].left-words[i-1].getBoundingClientRect().right)
     const hints=[...el.querySelectorAll('small,.phraseHint,.under')].map(x=>x.innerText).join(' | ')
     return {text:words.map(w=>w.textContent).join(' '),lines:tops.length,need,gap:Math.round(gap),height:Math.round(box.height),hints,over:el.scrollWidth>el.clientWidth+1}
   }))
   // Switching the translation off must leave every word where it was.
   const at=()=>p.evaluate(()=>[...document.querySelectorAll('#feed .w')].map(w=>Math.round(w.getBoundingClientRect().left)).join())
   const withHints=await at();await mode('Оригинал')
   if(await at()!==withHints)bad.push(width+'/'+font+' words move when hints are hidden')
   await mode('Под словами');await p.waitForSelector('#feed small')
   await p.addStyleTag({content:'#toast{display:none}'})
   await p.screenshot({path:env.shotPath('bubble-'+width+'-'+font)})
   const max=k=>Math.max(...rows.map(r=>r[k]))
   console.log(width+'px '+font+' · bubbles '+rows.length+' · lines max '+max('lines')+' (plain text '+max('need')+') · word gap max '+max('gap')+'px · height max '+max('height')+' total '+rows.reduce((a,r)=>a+r.height,0))
   for(const r of rows){
     // Word gaps round up: a sentence of four or more lines may wrap once more.
     if(r.lines>r.need+(r.need>3?1:0))bad.push(width+'/'+font+' translation adds lines: '+r.text)
     if(r.gap>font*.45)bad.push(width+'/'+font+' gap '+r.gap+'px: '+r.text)
     if(r.over)bad.push(width+'/'+font+' overflow: '+r.text)
   }
   if(errors.length)bad.push(...errors)
   if(width===390&&font===21&&report)for(const r of rows)console.log('   ',r.lines,r.text,'\n       ',r.hints)
   await ctx.close()
  }))
 }finally{await b.close()}
 if(report)console.log('issues',bad.length,bad)
 else{assert.deepEqual(bad,[]);console.log('PASS · one sentence stays whole, translation never moves the words')}
})().catch(e=>{console.error(e);process.exitCode=1})
