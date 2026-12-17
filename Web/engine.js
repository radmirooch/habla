import {recognizer,Transcript} from './recognizer.mjs'
let engine, transcript
onmessage=async ({data})=>{
  try {
    if(data==='load'){
      engine=await recognizer(async name=>{
        const cache=await caches.open('habla-es-2')
        const res=await cache.match(new URL(name,location.href))
        if(!res) throw Error('Нет пакета')
        return res.arrayBuffer()
      })
      postMessage('loaded')
    }else if(data==='start'){
      transcript=new Transcript()
      engine.start()
      postMessage('ready')
    }else if(data==='finish'){
      postMessage({...transcript.take(engine.finish()),spans:transcript.spans,draft:'',done:true})
    }else{
      const updates=engine.push(data)
      if(!updates.length)postMessage('ack')
      else{
        const result=transcript.take(updates)
        postMessage({...result,first:transcript.first,spans:transcript.spans})
      }
    }
  }catch{postMessage('failed')}
}
