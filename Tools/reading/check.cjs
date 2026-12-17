const {chromium}=require('playwright'), assert=require('assert/strict')
;(async()=>{
const b=await chromium.launch({headless:true,channel:'chrome'})
try{
 const p=await b.newPage({viewport:{width:1320,height:820}})
 const errors=[]
 p.on('pageerror',x=>errors.push(x.message))
 await p.goto(require('url').pathToFileURL(require('path').resolve('Habla Demo.html')).href)
 const shot=async name=>p.screenshot({path:'.build/reading/'+name+'.png'})
 await shot('home')
 await p.click('#play');await p.waitForTimeout(1100)
 assert(await p.evaluate(()=>audio.currentTime>0.5))
 await p.click('#play')
 for(const w of [1320,1024,390,320]){
  await p.setViewportSize({width:w,height:800})
  for(const mode of ['movie','dialog']){
   await p.click('[data-id='+mode+']')
   await p.evaluate(()=>seek(10900))
   await shot(mode+w)
   const failures=await p.evaluate(()=>{
     const bad=[]
     for(const g of ['word','group','off'])for(const size of [16,30,42]){
       s.gloss=g;s.size=size;s.ru=28;s.width=42;layout()
       for(const r of rows){
        if(r.w>box.clientWidth-36-(mode==='dialog'?28:0)){bad.push([g,size,r.w,box.clientWidth]);break}
        for(const p of r.parts){
         const a=p.el.firstChild.getBoundingClientRect(),h=p.hint.getBoundingClientRect()
         if(h.width&&Math.abs(a.x+a.width/2-h.x-h.width/2)>1)bad.push('center')
        }
       }
     }
     s=profiles[mode]=defaults(mode);options();layout()
     if(document.body.scrollWidth>innerWidth)bad.push('overflow')
     return bad
   })
   assert.deepEqual(failures,[]);console.log(mode,w,'OK')
  }
 }
 await p.setViewportSize({width:1320,height:820})
 await p.click('[data-id=movie]')
 await p.click('#reset')
 await p.check('#changes')
 const positions=await p.evaluate(()=>{
    const points=[]
    for(const t of [400,1020]){
      seek(t)
      const p=rows[0].parts
      points.push([p[1].el.firstChild.innerText,p[2].el.getBoundingClientRect().x])
    }
    return points
 })
 console.log(positions)
 assert.equal(positions[0][1],positions[1][1]);assert.notEqual(positions[0][0],positions[1][0])
 await p.selectOption('#speed','1.65')
 for(const v of ['A','B','C']){
    await p.click('[data-id='+v+']')
    const result=await p.evaluate(()=>{
      const j=cap, t=rows[j].show
      seek(t-1)
      const prev=rows[1].el.getBoundingClientRect().top
      time=t+1;draw()
      return [prev, rows[1].el.getAnimations().length, rows.filter(r=>r.el.classList.contains('show')).length]
    })
    console.log(v,result)
    if(v==='B')assert.equal(result[1],0)
    else assert(result[1]>0)
 }
 await p.click('#restart')
 await p.waitForFunction(()=>audio.ended,null,{timeout:24000})
 await p.waitForFunction(()=>!active,null,{timeout:8000})
 assert(await p.evaluate(()=>rows.at(-1).el.classList.contains('show')))
 assert.deepEqual(errors,[])
 console.log('PASS playback, pause, corrections, animation and end')
}finally{await b.close()}
})()
