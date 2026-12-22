// One translated line per bubble. The room for it is reserved before the
// translation exists, so its arrival never moves the original text.
// Confirmed lines are translated in order. Of a growing line only the latest
// text is translated, at most once in `gap` ms.
export class Phrases{
 constructor(files,onfail,gap=1400){
  this.files=files;this.onfail=onfail;this.gap=gap;this.done=new Map();this.queue=[];this.draft=null;this.busy=null;this.ready=false;this.last=0
  this.worker=new Worker('./translator.js')
  this.worker.onerror=()=>this.fail()
  this.worker.onmessage=({data})=>{
   if(data.failed)return this.fail()
   if(data.ready)this.ready=true
   else{
    const job=this.busy;this.busy=null
    const text=data.text.replace(/^\s*[-–—]\s*/,'').trim()
    this.done.set(job.text,text)
    if(this.done.size>400)this.done.delete(this.done.keys().next().value)
    for(const f of job.then)f(text)
   }
   this.next()
  }
  this.worker.postMessage({load:files})
 }
 get(text){return this.done.get(text)}
 want(text,then,draft=false){
  if(this.busy?.text===text){this.busy.then.push(then);return}
  const same=this.queue.find(j=>j.text===text)
  if(same){same.then.push(then);return}
  if(draft)this.draft={text,then:[then]}
  else{if(this.draft?.text===text)this.draft=null;this.queue.push({text,then:[then]})}
  this.next()
 }
 next(){
  if(!this.ready||this.busy||this.closed)return
  let job=this.queue.shift()
  // Recognition comes first: a slow phone translates only finished sentences.
  if(!job&&this.draft&&this.hold?.()){clearTimeout(this.timer);this.timer=setTimeout(()=>this.next(),500);return}
  if(!job&&this.draft){
   const wait=this.last+this.gap-performance.now()
   if(wait>0){clearTimeout(this.timer);this.timer=setTimeout(()=>this.next(),wait);return}
   job=this.draft;this.draft=null;this.last=performance.now()
  }
  if(job){this.busy=job;this.worker.postMessage({id:1,text:job.text})}
 }
 fail(){if(!this.closed){this.close();this.onfail()}}
 close(){this.closed=true;clearTimeout(this.timer);this.worker.terminate()}
}
