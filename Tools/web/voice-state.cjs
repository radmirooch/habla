// Late answers of the voice model. Run from the project root. No microphone or user data.
const fs=require('fs'),vm=require('vm'),assert=require('assert/strict')
const s=fs.readFileSync('Web/app.js','utf8'),model=fs.readFileSync('Web/model.js','utf8')
const pick=(a,b,from=s)=>{const start=from.indexOf(a),end=from.indexOf(b,start);assert(start>=0&&end>start,a);return from.slice(start,end)}
const pin=pick(" case 'pinVoice':"," case 'keepVoice':")
const mark=vm.runInNewContext('('+pick('function mark(','\nexport',model)+')')
function setup(){
 const nothing=()=>{}
 const ctx={window:{addEventListener(_,fn){ctx.hide=fn}},pendingRows:new WeakSet(),follow:true,sheet:{close:nothing},btn:()=>'',steady:{},storage:{status:{}},
  active:{rows:[{id:'1',text:'Hola',role:'unknown'},{id:'2',text:'Vale',role:'unknown',voice:2},{id:'3',text:'Ya',role:'unknown',voice:1}]},
  voiceRun:{tail:Promise.resolve(),said:0,reset(){this.didReset=true},close(){this.closed=true},slice:()=>[0],label:()=>1,claim(t){this.claimed=t;return true},encode:()=>new Promise((res,rej)=>{ctx.finish=res;ctx.fail=rej})},
  capture:{close:nothing},pauseAfter:true,pack:false,blocked:false,actingDemo:false,state:'ending',nextLanguage:null,draft:'',page:'dialog',
  db:{retention:'forever',lessons:[]},said:[],kept:[]}
 for(const k of ['updateFeed','save','render','letSleep','newTurn','closeSetup','discardVoice','cancel'])ctx[k]=nothing
 ctx.notify=x=>ctx.said.push(x);ctx.rememberOwner=v=>ctx.kept.push(v);ctx.modal=t=>ctx.asked=t
 ctx.db.chats=[ctx.active]
 vm.runInNewContext(pick('function assignVoice(','// Which rows continue')+pick('function finished()','function stop(')+pick("window.addEventListener('pagehide'",'\n})')+"\n})\nfunction pin(v){switch('pinVoice'){"+pin+"}}",ctx)
 return ctx
}
const tick=()=>new Promise(setImmediate)
const cases={
 async tapBeatsLateAnswer(){
   const ctx=setup(),row=ctx.active.rows[0]
   ctx.assignVoice(ctx.active,row,[{}]);ctx.pin('1|0');ctx.finish([1]);await tick()
   assert.equal(row.voice,0);assert.equal(row.role,'unknown');assert.equal(ctx.asked,undefined)
 },
 async oneTapNamesTheVoice(){
   const ctx=setup();ctx.active.rows.push({id:'4',text:'No',role:'unknown',voice:2})
   ctx.pin('2|0');assert.deepEqual(ctx.active.rows.map(x=>x.voice),[undefined,0,1,0])
   assert.equal(ctx.voiceRun.claimed,2);assert(ctx.asked);assert.deepEqual(ctx.kept,[])
 },
 async consentOnly(){
   for(const [remember,said,kept] of [[false,5,0],[true,5,1],[true,1,0]]){
     const ctx=setup();ctx.pauseAfter=false;Object.assign(ctx.voiceRun,{mine:[1],said,remember});ctx.finished()
     assert.equal(ctx.kept.length,kept);await tick()
   }
 },
 async historyWins(){
   const ctx=setup(),row=ctx.active.rows[0]
   row.voice=0;mark(ctx.db,ctx.active,0,'unknown','');assert.equal(row.voice,undefined)
   ctx.assignVoice(ctx.active,row,[{}]);mark(ctx.db,ctx.active,0,'other','');ctx.finish([1]);await tick()
   assert.equal(row.role,'other');assert.equal(row.voice,-1)
 },
 async failureKeepsSubtitles(){
   const ctx=setup();ctx.assignVoice(ctx.active,ctx.active.rows[0],[{}]);ctx.fail(Error());await tick();await tick()
   assert.equal(ctx.said.length,1);assert(!ctx.pendingRows.has(ctx.active.rows[0]))
 },
 async pause(){
   const ctx=setup(),worker=ctx.voiceRun
   ctx.finished();assert.equal(ctx.state,'paused');assert(worker.didReset);assert.equal(worker,ctx.voiceRun)
 },
 async leave(){
   const ctx=setup(),worker=ctx.voiceRun
   worker.remember=true;worker.mine=[1];worker.said=9
   ctx.finished();ctx.hide();assert(worker.closed);assert.equal(ctx.active,null);assert.equal(ctx.state,'idle');assert.deepEqual(ctx.kept,[])
 }
}
;(async()=>{for(const [name,test] of Object.entries(cases)){
 try{await test();console.log('PASS',name)}catch(e){console.log('FAIL',name,e.stack);process.exitCode=1}
}})()
