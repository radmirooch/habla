// Run one mobile session per language. Install from the test server, then
// disable the network and reload before opening the book or translator.
const {chromium}=require('playwright'),assert=require('node:assert/strict'),env=require('./env.cjs')
;(async()=>{
 const browser=await chromium.launch({channel:'chrome'})
 try {
  for(const [lang,term,line] of [
    ['es','indescriptible','Quiero leer este libro'],
    ['en','reconsideration','I want to read this book'],
    ['it','riconsiderazione','Voglio leggere questo libro'],
    ['pt','reconsideração','Quero ler este livro']
  ]){
   const ctx=await browser.newContext({viewport:{width:393,height:852},isMobile:true,hasTouch:true})
   const p=await ctx.newPage(),errors=[]
   p.on('pageerror',e=>errors.push(e.message))
   const act=a=>p.locator('[data-a="'+a+'"]:visible').last().click()
   await p.goto(env.URL)
   await p.evaluate(()=>navigator.serviceWorker.ready.then(()=>true))
   await p.waitForSelector('.token small')
   if(lang!=='es'){
     await act('languages')
     await p.click('[data-a=chooseLanguage][data-v="'+lang+'"]')
     await p.waitForSelector('.speech[lang='+lang+']')
     await act('close')
   }
   await act('settings')
   await act('packs')
   const ids=lang==='es'?['t:es']:['d:'+lang+'-ru','t:'+lang]
   for(const id of ids){
     await p.click('[data-a=packGet][data-v="'+id+'"]')
     await p.waitForSelector('[data-a=packRemove][data-v="'+id+'"]',{timeout:60000})
   }
   await act('close')
   await ctx.setOffline(true)
   await p.reload()
   await p.waitForSelector('.speech[lang='+lang+']')
   assert.equal(await p.evaluate(()=>navigator.onLine),false)
   await act('books')
   await p.waitForSelector('#results')
   await p.locator('#library input[type=file]').setInputFiles({name:'Offline.txt',mimeType:'text/plain',buffer:Buffer.from(term+'. '+line+'.')})
   const words=p.locator('article .word')
   const answer=async()=>{
     await p.waitForSelector('aside #fallback:has-text("Машинный перевод")')
     return p.inputValue('aside textarea')
   }
   await words.first().click()
   const single=await answer()
   assert.match(single,/[а-яё]/i)
   await words.nth(1).click()
   await p.click('[data-do=selectPhrase]')
   await words.last().click()
   const phrase=await answer()
   console.log(lang,term,single,phrase)
   assert.match(phrase,/книг/i)
   await p.click('[data-do=save]')
   await p.waitForSelector('aside:has-text("В словарике")')
   assert.deepEqual(errors,[])
   await ctx.close()
  }
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
