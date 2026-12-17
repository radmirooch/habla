import {recognizer,Transcript} from './recognizer.mjs'
// Files come from Cache Storage only: [cache name, URL] from the pack manifest.
let engine, transcript
async function read([name,url]){
  const cache=await caches.open(name)
  const res=await cache.match(new URL(url,location.href))
  if(!res) throw Object.assign(Error('Нет пакета. Загрузи его в настройках.'),{safe:true})
  return res.arrayBuffer()
}
onmessage=async ({data})=>{
  try {
    if(data?.type==='load'){
      engine=await recognizer(read,data.files)
      postMessage({loaded:true,languages:engine.languages})
    }else if(data?.type==='start'){
      transcript=new Transcript()
      engine.start(data.lang)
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
  }catch(e){
    // Never forward an arbitrary message: it might quote recognised text.
    postMessage({failed:e?.safe?e.message:'Ошибка модели. Попробуй загрузить пакет снова.'})
  }
}
