// Late answers of the voice model. Run from the project root. No microphone or user data.
const fs=require('fs'),vm=require('vm'),assert=require('assert/strict')
const s=fs.readFileSync('Web/app.js','utf8'),model=fs.readFileSync('Web/model.js','utf8')
const pick=(a,b,from=s)=>{const start=from.indexOf(a),end=from.indexOf(b,start);assert(start>=0&&end>start,a);return from.slice(start,end)}
const pin=pick(" case 'pinVoice':"," case 'keepVoice':")
const mark=vm.runInNewContext('('+pick('function mark(','\nexport',model)+')')
function setup(){
 const nothing=()=>{}
 const ctx={window:{addEventListener(_,fn){ctx.hide=fn}},pendingRows:new WeakSet(),OTHER:6,follow:true,sheet:{close:nothing},btn:()=>'',steady:{},storage:{status:{}},
  active:{rows:[{id:'1',text:'Hola',role:'unknown'},{id:'2',text:'Vale',role:'unknown',voice:2},{id:'3',text:'Ya',role:'unknown',voice:1}]},
  voiceRun:{tail:Promise.resolve(),said:0,reset(){this.didReset=true},close(){this.closed=true},slice:()=>[0],label:()=>1,deny(r){this.denied=r.id},claim(t){this.claimed=t;return true},encode:()=>new Promise((res,rej)=>{ctx.finish=res;ctx.fail=rej})},
  capture:{close:nothing},pauseAfter:true,pack:false,blocked:false,actingDemo:false,state:'ending',nextLanguage:null,draft:'',page:'dialog',
  db:{retention:'forever',lessons:[]},said:[],kept:[]}
 for(const k of ['updateFeed','save','render','letSleep','newTurn','closeSetup','discardVoice','cancel'])ctx[k]=nothing
 ctx.notify=x=>ctx.said.push(x);ctx.rememberOwner=v=>{if(ctx.full)throw Error('quota');ctx.kept.push(v)};ctx.modal=t=>ctx.asked=t
 ctx.db.chats=[ctx.active]
 vm.runInContext(pick('function assignVoice(','// Which rows continue')+pick('function finished()','function stop(')+pick("window.addEventListener('pagehide'",'\n})')+"\n})\nfunction pin(v){switch('pinVoice'){"+pin+"}}",vm.createContext(ctx))
 return ctx
}
const engine=async()=>{globalThis.Worker=class{};const {VoiceEngine}=await import('../../Web/voices.js'),v=i=>Array.from({length:256},(_,j)=>j===i?1:0);const e=new VoiceEngine(),label=e.label.bind(e);e.label=(v,row)=>label(v.v?v:{v},row);return {e,a:v(0),b:v(1)}}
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
     await tick();assert.equal(ctx.kept.length,kept)
   }
 },
 async lastReplyCountsAndForgettingWins(){
   for(const forget of [false,true]){
     const ctx=setup();let done;ctx.pauseAfter=false
     Object.assign(ctx.voiceRun,{mine:[1],said:2,remember:true,tail:new Promise(r=>done=r)});const worker=ctx.voiceRun
     ctx.finished();assert.equal(ctx.state,'idle');worker.said=3;if(forget)vm.runInContext('ownerEpoch++',ctx)
     done();await tick();assert.equal(ctx.kept.length,forget?0:1);assert(worker.closed)
   }
 },
 async fullStorage(){
   const ctx=setup();ctx.pauseAfter=false;ctx.full=true;const worker=ctx.voiceRun
   Object.assign(worker,{mine:[1],said:5,remember:true});ctx.finished();await tick()
   assert.equal(ctx.state,'idle');assert.equal(ctx.said.filter(x=>x.includes('не запомнен')).length,1);assert(worker.closed)
 },
 async notMe(){const ctx=setup();ctx.pin('2|2');assert.equal(ctx.voiceRun.denied,'2');assert(ctx.active.rows[1].pinned)},
 async oneNameForTheBubble(){const ctx=setup(),r=ctx.active.rows;vm.runInContext('bubbleRows',ctx).set(r[1],[r[1],r[2]]);ctx.pin('2|0');assert.deepEqual(r.map(x=>[x.voice,!!x.pinned]),[[undefined,false],[0,true],[0,true]])},
 // The voices themselves: numbers instead of sound.
 async consentIsForOneVoice(){
   const {e,a,b}=await engine();for(let i=0;i<3;i++){e.label(a,'a'+i);e.label(b,'b'+i)}
   assert(e.claim(1));e.remember=true;assert.equal(e.said,3)
   assert(e.claim(2));assert.equal(e.remember,false);assert.equal(e.said,3);assert(e.mine[1]>.99)
   assert.equal(e.claim(6),false,'a hand-made «someone else» is not a voice')
 },
 async correctionsTakeTheVoiceBack(){
   const {e,a,b}=await engine();for(let i=0;i<3;i++)e.label(a,'a'+i)
   e.claim(1);e.remember=true;e.deny('a0');assert.equal(e.said,2);assert(e.remember)
   e.deny('a1');e.deny('a2');assert.equal(e.mine,null);assert.equal(e.remember,false)
   // A reply that was refused before the claim is not part of my voice either.
   const f=(await engine()).e,mix=a.map((x,i)=>.6*x+.8*b[i]);f.label(b,'1');for(const r of '234')f.label(mix,r)
   f.deny('1');f.claim(1);assert(Math.abs(f.mine[0]-.6)<1e-6)
   e.known(a);e.label(a,'x');e.deny('x');assert.equal(e.mine,a);e.known(b);e.deny('none');assert.equal(e.mine,b)
 },
 async twoPeopleInOneReply(){
   const {e,a,b}=await engine(),mix=(x,y)=>a.map((p,i)=>x*p+y*b[i]+(i===5?Math.sqrt(1-x*x-y*y):0)),far=a.map((p,i)=>i===6?Math.sqrt(1-.09):.3*p)
   assert.equal(e.label({v:a,ends:[a,b]}),-1,'nobody is known yet');e.label(a);e.label(b)
   assert.equal(e.label({v:a,ends:[a,b]}),-1,'known voices take turns inside a reply')
   assert.equal(e.label({v:a,ends:[mix(.5,.1),far]}),1,'one voice in noise')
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
