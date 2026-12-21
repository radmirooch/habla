// Phrase translation on this device (Bergamot, MPL-2.0). Shared by the browser worker and macOS JavaScriptCore.
// The browser reads Cache Storage, Mac uses bundled files.
var Module={}
let service
const models=new Map()
async function read([name,url]){
 const r=await (await caches.open(name)).match(new URL(url,location.href))
 if(!r)throw Error('missing')
 return r.arrayBuffer()
}
function memory(buffer,align){
 const m=new Module.AlignedMemory(buffer.byteLength,align)
 m.getByteArrayView().set(new Int8Array(buffer))
 return m
}
// Plain int8 kernels are inside the engine itself.
const gemm={int8_prepare_a:'int8PrepareAFallback',int8_prepare_b:'int8PrepareBFallback',int8_prepare_b_from_transposed:'int8PrepareBFromTransposedFallback',
 int8_prepare_b_from_quantized_transposed:'int8PrepareBFromQuantizedTransposedFallback',int8_prepare_bias:'int8PrepareBiasFallback',
 int8_multiply_and_add_bias:'int8MultiplyAndAddBiasFallback',int8_select_columns_of_b:'int8SelectColumnsOfBFallback'}
function imports(info){
 return { ...info,wasm_gemm:Object.fromEntries(Object.entries(gemm).map(([k,f])=>[k,(...a)=>Module.asm[f](...a)])) }
}
function prepareOffline(wasm){
 Module.print=Module.printErr=()=>{}
 Module.instantiateWasm=(info,accept)=>{
  const instance=new WebAssembly.Instance(new WebAssembly.Module(wasm),imports(info))
  accept(instance)
  return instance.exports
 }
}
async function load({engine,route}){
 const wasm=await read(engine.wasm),glue=await read(engine.glue)
 await new Promise((resolve,reject)=>{
  Module.instantiateWasm=(info,accept)=>{
   WebAssembly.instantiate(wasm,imports(info)).then(x=>accept(x.instance)).catch(reject)
   return {}
  }
  Module.onRuntimeInitialized=resolve
  Module.onAbort=()=>reject(Error('memory'))
  const url=URL.createObjectURL(new Blob([glue],{type:'text/javascript'}))
  try{importScripts(url)}catch(e){reject(e)}finally{URL.revokeObjectURL(url)}
 })
 for(const [name,f] of route)addModel(name,await read(f.vocab),await read(f.model),await read(f.lex))
}
function addModel(name,vocab,model,lex){
  if(!service)service=new Module.BlockingService({cacheSize:0})
  const vocabs=new Module.AlignedMemoryList()
  vocabs.push_back(memory(vocab,64))
  models.set(name,new Module.TranslationModel(['beam-size: 1','normalize: 1.0','word-penalty: 0','cpu-threads: 0','gemm-precision: int8shiftAlphaAll','skip-cost: true','alignment: soft','quiet: true','quiet-translation: true','max-length-break: 128','mini-batch-words: 1024','workspace: 128','max-length-factor: 2.0'].join('\n')+'\n',
   memory(model,256),memory(lex,64),vocabs,null))
}
function translate(text){
 const input=new Module.VectorString(),options=new Module.VectorResponseOptions()
 input.push_back(text);options.push_back({alignment:false,html:false,qualityScores:false})
 const list=[...models.values()]
 const out=list.length>1?service.translateViaPivoting(...list,input,options):service.translate(...list,input,options)
 const result=out.get(0).getTranslatedText()
 input.delete();options.delete();out.delete()
 return result
}
onmessage=async({data})=>{
 try{
  if(data.load){await load(data.load);postMessage({ready:true})}
  else postMessage({id:data.id,text:translate(data.text)})
 }catch{postMessage({id:data.id,failed:true})} // never quote the text
}
