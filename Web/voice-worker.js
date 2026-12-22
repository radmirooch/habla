// A single-thread, offline embedding extractor. No text or audio leaves this worker.
importScripts('./ort.wasm.min.js')
ort.env.wasm.numThreads=1
ort.env.wasm.proxy=false
ort.env.wasm.wasmPaths=new URL('./',location.href).href
const N=512, mel=f=>1127*Math.log(1+f/700)
const bands=Array.from({length:80},()=>[])
for(let k=1;k<256;k++){
 const x=(mel(k*16000/N)-mel(20))*81/(mel(8000)-mel(20))-1
 for(const j of [Math.floor(x),Math.ceil(x)])if(bands[j])bands[j].push([k,1-Math.abs(j-x)])
}
const win=Float64Array.from({length:400},(_,i)=>(.5-.5*Math.cos(2*Math.PI*i/399))**.85)
const cos=win.map((_,i)=>Math.cos(2*Math.PI*i/N)),sin=win.map((_,i)=>-Math.sin(2*Math.PI*i/N))
function features(samples){
 const count=1+Math.floor((samples.length-400)/160)
 const out=new Float32Array(count*80),sum=new Float64Array(80),x=new Float64Array(N),y=new Float64Array(N)
 for(let t=0;t<count;t++){
   const pos=160*t
   let dc=0
   for(let i=0;i<400;i++)dc+=samples[pos+i]/400
   x.fill(0);y.fill(0)
   let prev=samples[pos]-dc
   for(let i=0;i<400;i++){
     const a=samples[pos+i]-dc
     x[i]=32768*(a-.97*prev)*win[i];prev=a
   }
   for(let i=1,j=0;i<N;i++){
     let b=N>>1
     while(j&b){j^=b;b>>=1}
     j^=b
     if(i<j){const z=x[i];x[i]=x[j];x[j]=z}
   }
   for(let h=1;h<N;h*=2)for(let a=0;a<N;a+=2*h)for(let b=0;b<h;b++){
     const i=a+b,j=i+h,k=b*N/(2*h)
     const re=cos[k]*x[j]-sin[k]*y[j],im=sin[k]*x[j]+cos[k]*y[j]
     x[j]=x[i]-re;y[j]=y[i]-im;x[i]+=re;y[i]+=im
   }
   for(let i=0;i<256;i++)x[i]=x[i]*x[i]+y[i]*y[i]
   for(let i=0;i<80;i++){
     let energy=0
     for(const [k,w] of bands[i])energy+=w*x[k]
     const value=Math.log(Math.max(1.19e-7,energy))
     out[80*t+i]=value;sum[i]+=value
   }
 }
 for(let i=0;i<out.length;i++)out[i]-=sum[i%80]/count
 return new ort.Tensor('float32',out,[1,count,80])
}
let model
async function load(){
 const cache=await caches.open('habla-voices-1')
 const read=async name=>(await cache.match(new URL(name,location.href))).arrayBuffer()
 ort.env.wasm.wasmBinary=await read('ort-wasm-simd-threaded.wasm')
 return ort.InferenceSession.create(await read('voice.onnx'),{executionProviders:['wasm']})
}
async function embed(pcm){
 const session=await (model??=load())
 const result=(await session.run({feats:features(pcm)})).embs.data
 const norm=Math.hypot(...result)
 if(!Number.isFinite(norm)||norm===0)throw Error()
 return Array.from(result,n=>n/norm)
}
onmessage=async({data:{pcm:data,training}})=>{
 try{
   if(!training&&data.length>=40000){
     const n=Math.min(30000,Math.floor(data.length/2))
     const a=await embed(data.subarray(0,n)),b=await embed(data.subarray(-n))
     const alike=a.reduce((n,x,i)=>n+x*b[i],0),ends=[a,b]
     // Both ends cover the whole reply: their mean describes it as well.
     if(data.length<=60000){const size=Math.sqrt(2+2*alike);postMessage({v:a.map((x,i)=>(x+b[i])/size),ends});return}
     postMessage({v:await embed(data),ends});return
   }
   const v=await embed(data)
   postMessage(training?v:{v})
 }catch{postMessage('failed')}
}
