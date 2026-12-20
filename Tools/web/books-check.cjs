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
    await p.evaluate(async()=>{await navigator.serviceWorker.ready})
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
    await act('catalog')
    await act('download','sur')
    await p.waitForSelector('article')
    await snap('reader')
    await act('mine')
    await add('sample.epub',epub)
    await p.waitForSelector('article')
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
    await act('prev')
    await p.waitForSelector('article:has-text("Hola")')
    await p.locator('article button').filter({hasText:/^casa$/}).click()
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
    assert.deepEqual(errors,[])
    console.log('PASS · catalog, EPUB, TXT, offline reload, bookmark, translation, quiz and practice')
  }catch(e){
    console.error(errors,await p.locator('#library').evaluate(el=>el.shadowRoot?.textContent.slice(-340)).catch(()=>null))
    await snap('failure');throw e
  }
 }finally{await ctx.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
