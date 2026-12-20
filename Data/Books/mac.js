;(async()=>{
  const host=document.querySelector('#library')
  const call=(op,key='',value='')=>window.webkit.messageHandlers.library.postMessage({op,key,value})
  const lang=await call('language')
  host.classList.toggle('dark',await call('dark'))
  await window.mountBooks(host,{
    lang,
    list:async()=>(await call('list')).map(s=>JSON.parse(s)),
    get:async key=>JSON.parse(await call('get',key)),
    put:(key,value)=>call('put',key,JSON.stringify(value)),
    remove:key=>call('remove',key),
    story:id=>call('story',id),
    fallback:key=>call('fallback',key),
    lookup:key=>call('lookup',key),
    word:(key,value)=>call('word',key,value)
  })
})()
