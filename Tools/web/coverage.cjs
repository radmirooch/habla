// Usage: HABLA_URL=http://127.0.0.1:8765/ node Tools/web/coverage.cjs es book.txt
// Optional evaluation with public texts only. No source or output is logged.
// The app must be served locally. Fetch the released assets first, then disconnect.
const fs=require('node:fs'), assert=require('node:assert/strict')
const {chromium}=require('playwright'), env=require('./env.cjs')
const [lang,...paths]=process.argv.slice(2)
assert(['127.0.0.1','localhost','[::1]'].includes(new URL(env.URL).hostname))
assert(['es','en','it','pt'].includes(lang)&&paths.length)
const freq=new Map()
for(const path of paths){
 let text=fs.readFileSync(path,'utf8')
 if(path.endsWith('.conllu')){
   text=text.split(/\r?\n/).filter(l=>l.startsWith('# text = ')).map(l=>l.slice(9)).join('\n')
   assert(text,'Missing # text records')
 }
 const tokens=text.toLowerCase().normalize('NFC').replaceAll('’',"'").match(/[\p{L}\p{M}]+(?:['\-][\p{L}\p{M}]+)*/gu)||[]
 for(const word of tokens)freq.set(word,(freq.get(word)||0)+1)
}
assert(freq.size)
;(async()=>{
 const b=await chromium.launch({channel:'chrome'})
 try{
   const ctx=await b.newContext()
   const p=await ctx.newPage()
   await p.goto(env.URL)
   await p.evaluate(()=>navigator.serviceWorker.ready.then(()=>true))
   await p.evaluate(async lang=>{
     const m=await import('./packs.js'),catalog=await m.loadCatalog(),build=await m.loadBuild()
     const t=m.translatorFor(lang,catalog),d=m.dictionaryFor(lang,catalog)
     await m.download(m.bundled(d,build)?t.list:[d,...t.list])
   },lang)
   await ctx.setOffline(true)
   await p.reload()
   const result=await p.evaluate(async({lang,list})=>{
     if(navigator.onLine)throw Error('Expected offline mode')
     const m=await import('./packs.js'),catalog=await m.loadCatalog(),build=await m.loadBuild()
     const dict=await m.readDictionary(m.dictionaryFor(lang,catalog),build)
     const worker=new Worker('./translator.js')
     const request=data=>new Promise((resolve,reject)=>{
       const timer=setTimeout(()=>reject(Error('Timeout')),15000)
       worker.onmessage=e=>{clearTimeout(timer);if(e.data.failed)reject(Error('Translation failed'));else resolve(e.data.text)}
       worker.onerror=()=>reject(Error('Worker failed'))
       worker.postMessage(data)
     })
     await request({load:m.translatorFor(lang,catalog).files})
     let tokens=0,direct=0,parts=0,machine=0,missing=0,uniqueMissing=0
     for(const [word,n] of list){
       tokens+=n
       if(Object.hasOwn(dict,word)){direct+=n;continue}
       if(m.wordPair(dict,lang,word)){parts+=n;continue}
       const answer=word.length<=120?(await request({id:1,text:word})).trim():''
       if(/[а-яё]/i.test(answer)&&answer.length<=600)machine+=n
       else {missing+=n;uniqueMissing++}
     }
     worker.terminate()
     const percent=n=>+(100*n/tokens).toFixed(2)
     return {lang,tokens,direct,parts,machine,missing,unique:list.length,uniqueMissing,
       dictionaryPercent:percent(direct+parts),responsePercent:percent(tokens-missing)}
   },{lang,list:[...freq]})
   console.log(JSON.stringify(result))
 }finally{await b.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
