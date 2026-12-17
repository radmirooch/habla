// Paired A/B on exactly the same synthetic samples. Includes pauses for endpoint
// detection. Simulated lag uses actual compute times and nominal block arrivals.
import {readFileSync,existsSync,writeFileSync} from 'node:fs'
import {execFileSync} from 'node:child_process'
import assert from 'node:assert/strict'
import * as current from '../../Web/recognizer.mjs'
const out=process.env.HABLA_OUT||'.build'
const fixtures=out+'/speech-corpus/'
const examples=JSON.parse(readFileSync(fixtures+'truth.json'))
const baseline='.build/web-v1/'
const previous=existsSync(baseline+'recognizer.mjs')?await import('../../.build/web-v1/recognizer.mjs'):null
const currentRead=name=>readFileSync('.build/mobile/'+name)
const oldRead=name=>name==='engine.wasm'?execFileSync('unzip',['-p',baseline+'Habla-Web.zip',name],{maxBuffer:2000000}):currentRead(name)
const tests=[{name:'mobile',engine:await current.recognizer(currentRead),Transcript:current.Transcript,size:640}]
if(previous)tests.push({name:'previous',engine:await previous.recognizer(oldRead),Transcript:previous.Transcript,size:1600})
const words=text=>text.toLowerCase().normalize('NFC').match(/[\p{L}\p{N}]+/gu)||[]
function distance(a,b){
 let costs=Array.from({length:b.length+1},(_,i)=>i)
 for(let i=0;i<a.length;i++){
   const next=[i+1]
   for(let j=0;j<b.length;j++)next.push(Math.min(next[j]+1,costs[j+1]+1,costs[j]+Number(a[i]!==b[j])))
   costs=next
 }
 return costs[b.length]
}
const all=[]
for(const [i,[voice,rate,reference]] of examples.entries()){
 const buffer=readFileSync(fixtures+i+'.pcm')
 const speech=new Int16Array(buffer.buffer,buffer.byteOffset,buffer.byteLength/2)
 const samples=new Float32Array(speech.length+56000)
 samples.set(Float32Array.from(speech,x=>x/32768))
 for(const test of (i%2?[...tests].reverse():tests)){
   const {engine,Transcript,size,name}=test
   const t=new Transcript(),lines=[]
   engine.start()
   let time=0,first=0,total=0,firstInput=0,changes=0,maxLag=0,prior='',confirmed=0
   for(let start=0;start<samples.length;start+=size){
     const due=Math.min(samples.length,start+size)/16
     const now=performance.now()
     const result=t.take(engine.push(samples.subarray(start,start+size)))
     const cost=performance.now()-now
     total+=cost
     time=Math.max(time,due)+cost
     if(!first&&result.draft){first=time;firstInput=due}
     if(prior&&result.draft&&!result.draft.startsWith(prior)&&!result.lines.length)changes++
     prior=result.draft
     if(result.lines.length){lines.push(...result.lines);confirmed=time}
     maxLag=Math.max(maxLag,time-due)
   }
   lines.push(...t.take(engine.finish()).lines)
   const output=lines.join(' ')
   const ref=words(reference),recognized=words(output)
   const record={i,name,voice,rate,reference,output,n:ref.length,errors:distance(ref,recognized),firstInput,first,total,maxLag,changes,confirmed}
   assert(first&&recognized.length)
   all.push(record)
   console.log(i,name,record.errors+'/'+record.n,output)
 }
}
writeFileSync(out+'/corpus-report.json',JSON.stringify(all,null,2))
for(const {name} of tests){
 const records=all.filter(r=>r.name===name)
 const metrics={}
 for(const key of ['firstInput','first','total','maxLag','changes']){
   const a=records.map(r=>r[key]).sort((a,b)=>a-b)
   metrics[key]=[.5,.95].map(q=>Math.round(a[Math.ceil(a.length*q)-1]))
 }
 const sum=k=>records.reduce((a,r)=>a+r[k],0)
 console.log(JSON.stringify({name,n:sum('n'),errors:sum('errors'),WER:sum('errors')/sum('n'),metrics}))
}
