// Run from the project root. No microphone or user data.
const fs=require('fs'),vm=require('vm'),assert=require('assert/strict')
const root='Web'
const s=fs.readFileSync(root+'/app.js','utf8')
const pick=(a,b)=>{const start=s.indexOf(a),end=s.indexOf(b,start);assert(start>=0&&end>start);return s.slice(start,end)}
const pin=pick(" case 'pinVoice':"," case 'voicePanel':")
const model=fs.readFileSync(root+'/model.js','utf8')
const mark=vm.runInNewContext('('+model.slice(model.indexOf('function mark('),model.indexOf('export function removeChat('))+')')
function setup(){
 const code=pick('function updateFeed(', 'let voiceAI=')+pick('function assignVoice(','function commit(')+pick('function finished()','function stop(')+pick("window.addEventListener('pagehide'",'render()\nif(\'serviceWorker')
 const f={children:[],replaceChildren(){this.children=[]},append(n){this.children.push(n)}}
 const ctx={f,document:{createElement(){return {dataset:{},querySelector(){return null},append(n){this.label=n}}}},window:{addEventListener(_,fn){ctx.hide=fn}},$:()=>f,follow:true,sheet:{close(){}},db:{timing:true},active:{rows:[{id:'1',text:'Hola',role:'unknown'}]},voiceRun:{reset(){this.didReset=true},close(){this.closed=true},slice(){return [0]},encode(){return new Promise(res=>ctx.finish=res)}},voiceName:String,owner:()=>true,patchLine(){},save(){},render(){},capture:{close(){}},pauseAfter:true,pack:false,blocked:false,actingDemo:false,state:'ending',closeSetup(){},discardVoice(){},cancel(){}}
 ctx.db.chats=[ctx.active]
 vm.runInNewContext(code+"\nfunction pin(v){switch('pinVoice'){"+pin+"}}",ctx)
 
 ctx.db.lessons=[]
 ctx.identify=()=>0
 ctx.document.querySelectorAll=()=>[]
 return ctx
}
const cases={
 async manual(){
   const ctx=setup(),row=ctx.active.rows[0]
   ctx.identify=()=>1
   ctx.assignVoice(ctx.active,row,[{}]);ctx.pin('1|0')
   assert.equal(ctx.f.children[0].label.textContent,'Я')
   ctx.finish([1]);await new Promise(setImmediate)
   assert.equal(row.voice,0)
   assert.equal(row.role,'unknown')
 },
 async history(){
   const ctx=setup(),row=ctx.active.rows[0]
   row.voice=0
   mark(ctx.db,ctx.active,0,'unknown','')
   assert.equal(row.voice,undefined)
 },
 async late(){
   const ctx=setup(),row=ctx.active.rows[0]
   ctx.assignVoice(ctx.active,row,[{}])
   mark(ctx.db,ctx.active,0,'unknown','')
   ctx.finish([1]);await new Promise(setImmediate)
   assert.equal(row.voice,undefined)
 },
 async pause(){
   const ctx=setup(),worker=ctx.voiceRun
   ctx.finished()
   assert.equal(ctx.state,'paused');assert.equal(worker.didReset,true)
   assert.equal(worker,ctx.voiceRun)
 },
 async leavePaused(){
   const ctx=setup(),worker=ctx.voiceRun
   ctx.finished();ctx.hide()
   assert.equal(worker.closed,true);assert.equal(ctx.active,null)
   assert.equal(ctx.state,'idle')
 },
 async leavePending(){
   const ctx=setup()
   ctx.hide()
   assert.equal(ctx.pauseAfter,false);assert.equal(ctx.capture,null)
 }
}
;(async()=>{
 for(const [name,test] of Object.entries(cases)){
   try{await test();console.log('PASS',name)}
   catch(e){console.log('FAIL',name,e.message);process.exitCode=1}
 }
})()
