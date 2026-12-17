import {readFile} from 'node:fs/promises'
import assert from 'node:assert/strict'
import {recognizer,Transcript} from '../../Web/recognizer.mjs'
const r=await recognizer(f=>readFile('.build/mobile/'+f))
const wav=await readFile('.build/phone-test.wav')
const offset=wav.indexOf('data')+8
const samples=Float32Array.from(new Int16Array(wav.buffer,wav.byteOffset+offset,wav.readUInt32LE(offset-4)/2),x=>x/32768)
for (let i=0;i<2;i++){
  const t=new Transcript(), lines=[]
  r.start()
  const start=performance.now()
  let drafts=0
  for(let k=0;k<samples.length;k+=1600){
    const part=t.take(r.push(samples.subarray(k,k+1600)))
    lines.push(...part.lines)
    if(part.draft) drafts++
  }
  lines.push(...t.take(r.finish()).lines)
  console.log('Audio',samples.length/16000,'s, compute',(performance.now()-start).toFixed(0),'ms, drafts',drafts,lines)
  assert(drafts && lines.join(' ').includes('tenías razón'))
}
