// Local fixtures only. No catalog request leaves the browser.
const {chromium}=require('playwright')
const assert=require('node:assert/strict')
const {execFileSync}=require('node:child_process')
const env=require('./env.cjs')
const epub=execFileSync('python3',['-c',String.raw`
from zipfile import ZipFile, ZIP_DEFLATED
from io import BytesIO
import sys
buf=BytesIO()
with ZipFile(buf,'w',ZIP_DEFLATED) as z:
 z.writestr('META-INF/container.xml','<container><rootfile full-path="OEBPS/book.opf"/></container>')
 z.writestr('OEBPS/book.opf','<package><title>Mi casa</title><manifest><item id="b" href="../b.xhtml" media-type="application/xhtml+xml"/><item id="a" href="a.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="a"/><itemref idref="b"/></spine></package>')
 z.writestr('b.xhtml','<html><body><p>La ventana</p></body></html>')
 z.writestr('OEBPS/a.xhtml','<html xmlns="http://www.w3.org/1999/xhtml"><body><script>alert(1)</script><img src="https://book.invalid/track"/><p>Hola casa</p><p>¡Qué día!</p></body></html>')
sys.stdout.buffer.write(buf.getvalue())
`])
;(async()=>{
 // Use disk-backed storage, as in an installed app. Incognito keeps blobs in memory.
 const ctx=await chromium.launchPersistentContext('',{channel:'chrome',headless:true,
   viewport:{width:390,height:844},isMobile:true,hasTouch:true})
 try{
  const p=await ctx.newPage(), errors=[]
  p.setDefaultTimeout(7000)
  p.on('pageerror',e=>errors.push(e.message))
  p.on('request',r=>{if(r.url().includes('book.invalid'))errors.push('remote image')})
  const act=(a,v='')=>p.locator('[data-do='+a+']'+(v?'[value="'+v+'"]':'')).first().click()
  const snap=async name=>p.screenshot({path:env.shotPath(name)})
  const open=async()=>{
    await p.goto(env.URL)
    await p.waitForSelector('[data-a=books]')
    await p.click('[data-a=books]')
    await p.waitForSelector('#results')
  }
  const add=async (name,buffer)=>p.locator('#library input[type=file]').setInputFiles({name,buffer,mimeType:name.endsWith('epub')?'application/epub+zip':'text/plain'})
  try{
    await open()
    await p.evaluate(async()=>{
      await navigator.serviceWorker.ready
      const store=await (await import('./storage.js')).library()
      await store.put('size',23) // 0.19.0 preference
    })
    await open()
    await act('catalog')
    await snap('catalog')
    assert.equal(await p.locator('.tile').count(),24)
    // Exercise the large Latin-1 catalog path without contacting GitHub.
    // Vary the text so compression cannot hide Chrome's deferred blob reads.
    const novel=Buffer.alloc(2155394)
    let seed=23
    for(let i=0;i<novel.length;i++){
      seed=(Math.imul(seed,1664525)+1013904223)>>>0
      novel[i]=i%7===6?32:97+(seed>>>24)%26
    }
    novel.write('El niño vive en una casa. ',0,'latin1')
    await p.route('https://raw.githubusercontent.com/**',r=>r.fulfill({
      body:novel,headers:{'access-control-allow-origin':'*','content-type':'text/plain'}
    }))
    await act('download','pg2000')
    await p.waitForSelector('article:has-text("niño")')
    await act('jump')
    await p.fill('#options input','2000')
    await act('go')
    await p.waitForSelector('[data-do=jump]:has-text("2000 /")')
    await act('mine')
    // Numbers stay in a phrase. A clean-up during an import wins over the import.
    await add('Edad.txt',Buffer.from('Tiene 15 años. Hola, casa.'))
    await p.waitForSelector('article:has-text("Tiene")')
    await p.locator('.word').nth(0).click()
    await act('selectPhrase')
    await p.locator('.word').nth(1).click()
    await p.locator('aside',{hasText:/tiene 15 años/i}).waitFor()
    await act('mine')
    await p.evaluate(async()=>{
      const s=await (await import('./storage.js')).library()
      for(const b of await s.metadata())if(b.title==='Edad'){await s.remove('text-'+b.id);await s.remove('meta-'+b.id)}
    })
    await open()
    await act('catalog')
    await act('download','sur')
    await p.waitForSelector('article')
    await snap('reader')
    const article=p.locator('article')
    const style=()=>article.evaluate(el=>{
      const css=getComputedStyle(el)
      return [css.fontSize,css.fontFamily,css.lineHeight,css.paddingLeft,el.closest('#view').dataset.theme,el.closest('#view').classList.contains('plain')]
    })
    const pref=(key,value)=>p.locator('[data-pref='+key+'][value="'+value+'"]').click()
    assert.equal((await style())[0],'23px')
    await act('type')
    await snap('appearance')
    await pref('theme','light')
    assert.equal((await style())[4],'light')
    await pref('theme','night')
    await p.selectOption('#face','palatino')
    await pref('size','1')
    await pref('spacing','loose')
    await pref('margin','loose')
    await p.uncheck('#highlight')
    await snap('appearance-night')
    const chosen=await style()
    assert.equal(chosen[0],'24px')
    assert.match(chosen[1],/Palatino/)
    assert.deepEqual(chosen.slice(2),['45.6px','35.1px','night',true])
    await act('done')
    await p.locator('#view').evaluate(v=>v.scrollTop=320)
    const firstVisible=await p.locator('#view').evaluate(v=>Array.from(v.querySelectorAll('.word')).find(el=>el.getBoundingClientRect().top>=v.querySelector('.tools').getBoundingClientRect().bottom).dataset.index)
    await act('type')
    await pref('spacing','tight')
    await snap('appearance-scrolled')
    assert(await article.evaluate((el,n)=>{
      const top=el.closest('#view').querySelector('.tools').getBoundingClientRect().bottom
      return el.querySelectorAll('.word')[n].getBoundingClientRect().top>=top-1
    },firstVisible))
    await pref('spacing','loose')
    await act('done')
    await act('mine')
    await add('sample.epub',epub)
    await p.waitForSelector('article')
    assert.deepEqual(await style(),chosen)
    assert.match(await p.locator('article').innerText(),/Hola casa/)
    assert.equal(await p.locator('article script,article img').count(),0)
    await act('next')
    await p.waitForSelector('article:has-text("ventana")')
    await act('mark')
    await p.waitForSelector('.filled')
    await act('mine')
    await snap('shelf')
    await ctx.setOffline(true)
    await open()
    await act('open','pg2000')
    await p.waitForSelector('[data-do=jump]:has-text("2000 /")')
    await act('mine')
    await act('open',await p.locator('.tile').filter({hasText:'Mi casa'}).locator('[data-do=open]').getAttribute('value'))
    await p.waitForSelector('.filled')
    assert.deepEqual(await style(),chosen)
    await act('type')
    await p.setViewportSize({width:970,height:710})
    assert(await p.locator('#appearance').evaluate(panel=>Array.from(panel.children).every((el,i,rows)=>
      !i||el.getBoundingClientRect().top>=rows[i-1].getBoundingClientRect().bottom)))
    await p.setViewportSize({width:320,height:568})
    await snap('appearance-small')
    await p.locator('[data-pref=reset]').click()
    await act('done')
    await p.setViewportSize({width:390,height:844})
    assert.equal((await style())[0],'21px')
    assert.deepEqual((await style()).slice(4),['auto',false])
    await act('prev')
    await p.waitForSelector('article:has-text("Hola")')
    await p.locator('article .word').filter({hasText:/^casa$/}).click()
    await p.waitForSelector('aside:has-text("дом")')
    await snap('translate')
    await act('save')
    await p.waitForSelector('aside:has-text("В словарике")')
    assert.ok((await env.state(p)).words.some(w=>w.key==='casa'&&w.scheduled&&w.meaning.includes('дом')))
    await act('quiz')
    await p.fill('aside input','casa')
    await act('answer')
    await p.waitForSelector('aside:has-text("В словарике")')
    await act('mine')
    await add('prueba.txt',Buffer.from('Hola amigo. <img src=x> '.repeat(130)))
    await p.waitForSelector('article')
    assert.equal(await p.locator('article img').count(),0)
    await p.emulateMedia({colorScheme:'dark'})
    await p.waitForSelector('#library.dark')
    await snap('dark')
    await act('mine')
    await snap('dark-shelf')
    await add('bad.epub',Buffer.from('bad'))
    await p.waitForSelector('#library [role=status]:has-text("EPUB")')
    // Erasing everything wins over a book that is still being downloaded.
    let release
    await p.unroute('https://raw.githubusercontent.com/**')
    await p.route('https://raw.githubusercontent.com/**',async r=>{await new Promise(go=>release=go);await r.fulfill({
      body:novel,headers:{'access-control-allow-origin':'*','content-type':'text/plain'}})})
    await open()
    await p.evaluate(async()=>(await (await import('./storage.js')).library()).clear())
    await open()
    await act('catalog')
    await act('download','pg2000')
    while(!release)await p.waitForTimeout(50)
    await p.evaluate(async()=>(await (await import('./storage.js')).library()).clear())
    release()
    await p.waitForSelector('#library [role=status]:has-text("очищена")')
    assert.equal(await p.evaluate(async()=>(await (await (await import('./storage.js')).library()).metadata()).length),0)
    assert.deepEqual(errors,[])
    console.log('PASS · catalog, EPUB, TXT, offline reload, bookmark, translation, quiz and practice')
  }catch(e){
    console.error(errors,await p.locator('#library').evaluate(el=>el.shadowRoot?.textContent.slice(-340)).catch(()=>null))
    await snap('failure');throw e
  }
 }finally{await ctx.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
