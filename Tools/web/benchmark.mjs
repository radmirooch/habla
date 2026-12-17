// Replay synthetic audio in a continuous session. Without --pace, simulate a
// serial queue with real compute costs and nominal arrival times.
import {readFileSync} from 'node:fs'
import {recognizer,Transcript} from '../../Web/recognizer.mjs'
const read=name=>readFileSync('.build/mobile/'+name)
const wav=readFileSync('.build/phone-test.wav'),offset=wav.indexOf('data')+8
const sample=Float32Array.from(new Int16Array(wav.buffer,wav.byteOffset+offset,wav.readUInt32LE(offset-4)/2),x=>x/32768)
const cycle=new Float32Array(96000)
cycle.set(sample)
const [count=5,size=640,low=1]=process.argv.slice(2).map(Number)
const pace=process.argv.includes('--pace')
const stats={first:[],commit:[],maxLag:[],compute:[],changes:[]}
function report(){
 const q=(a,p)=>Math.round(a.slice().sort((a,b)=>a-b)[Math.ceil(a.length*p)-1])
 console.log('median/p95',Object.fromEntries(Object.entries(stats).map(([k,a])=>[k,[q(a,.5),q(a,.95)]])))
}
const now=()=>performance.now()
const start=now(), engine=await recognizer(read)
engine.start(low)
const t=new Transcript()
console.log({size,low,pace,init:Math.round(now()-start),duration:sample.length/16})
let time=0,hits=0,commits=0,miss=0
const begin=now()
for(let i=0;i<count;i++){
 let first=false,commit=false,changes=0,prev='',work=0,maxLag=0
 for(let j=0;j<cycle.length;j+=size){
   const due=i*6000+Math.min(j+size,cycle.length)/16
   if(pace&&due>now()-begin)await new Promise(r=>setTimeout(r,due-(now()-begin)))
   const tick=now(),events=engine.push(cycle.subarray(j,j+size)), out=t.take(events)
   const cost=now()-tick
   work+=cost
   time=pace?now()-begin:Math.max(time,due)+cost
   maxLag=Math.max(maxLag,time-due)
   if(out.draft&&!first){stats.first.push(time-i*6000);first=true}
   if(out.draft&&prev&&!out.draft.startsWith(prev))changes++
   prev=out.draft
   for(const line of out.lines){
     commits++
     if(line.includes('tenías razón'))hits++
     if(i===0)console.log(line)
     if(!commit){stats.commit.push(time-i*6000-sample.length/16);commit=true}
   }
 }
 if(!first||!commit)miss++
 stats.maxLag.push(maxLag);stats.compute.push(work);stats.changes.push(changes)
 if(i===count-1||(i+1)%10===0){console.log({cycles:i+1,commits,hits,miss,rss:Math.round(process.memoryUsage().rss/1048576)});report()}
}
console.log('finish',t.take(engine.finish()))
if(hits!==count||miss||commits!==count)process.exitCode=1
