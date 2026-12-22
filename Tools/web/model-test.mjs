import assert from 'node:assert/strict'
import {empty,suggestion,review,mark,removeChat,importWords,endpoint,parseLesson,blocks} from '../../Web/model.js'
import {Transcript} from '../../Web/recognizer.mjs'
import {readFileSync} from 'node:fs'
import vm from 'node:vm'
const source='Yo no sabe dónde está.'
assert.equal(suggestion(source).correction,'Yo no sé dónde está.')
assert.equal(suggestion('Nosotros tengo tiempo').correction,'Nosotros tenemos tiempo')
for(const v of ['Vos tenés frío','Yo sé','Nosotros tenemos','Yo y ella sabemos'])assert.equal(suggestion(v),undefined)
assert.equal(parseLesson('{"correct":true}',source),null)
assert.throws(()=>parseLesson('{}',source))
for(const url of ['http://teacher.test','https://someone:pass@teacher.test','https://teacher.test/?key=test'])assert.throws(()=>endpoint(url))
const db=empty(), c={id:'a',rows:[{id:'b'}]}
db.chats.push(c)
mark(db,c,0,'me',source)
db.lessons.push({row:'b',chat:'a'})
mark(db,c,0,'other',source)
assert.equal(db.lessons.length,0)
assert.throws(()=>mark(db,{...c,movie:true},0,'me',source))
removeChat(db,c)
assert.equal(db.chats.length,0)
const file={sourceLanguage:'es',translationLanguage:'ru',entries:[{word:'Hola',translation:'Привет'}]}
assert.equal(importWords(db,file),1)
assert.equal(importWords(db,file),0)
const card=db.words[0]
review(card,true,0);review(card,false,1)
assert.equal(card.due,86400000)
review(card,false,86400000)
assert.equal(card.due,87000000)
const dict=JSON.parse(readFileSync('Data/dict/es-ru.json'))
assert.equal(blocks('Me di cuenta de que tenías razón.',dict,new Map()).length,2)
const tr=new Transcript(), word={text:'Hola',start:0,end:1}, next={...word,start:1,end:2}
assert.deepEqual(tr.take([{type:'partial',open:[word],tail:[next]},{type:'commit',words:[word]}]),{lines:['Hola'],start:1,draft:'Hola'})
assert.deepEqual(tr.take([{type:'commit',words:[word,next]}]),{lines:['Hola'],start:null,draft:''})
for(const sampleRate of [44100,48000]){
 let n=0, processor
 class AudioWorkletProcessor{port={postMessage:data=>{if(data!=='end')n+=data.length}}}
 vm.runInNewContext(readFileSync('Web/mic.js','utf8'),{sampleRate,AudioWorkletProcessor,registerProcessor:(_,Ctor)=>processor=new Ctor()})
 for(let i=0;i<sampleRate;i+=128)processor.process([[new Float32Array(Math.min(128,sampleRate-i))]])
 processor.port.onmessage()
 assert.equal(n,16000)
}
console.log('PASS',Object.keys(dict).length,'entries, grammar, roles, reviews, import, AI format, overlap, audio rates')
const {sentencesOf,Steady,sameTurn,splitLine,captionRows,sentenceAt,answerFeedback,daily,gradeWord}=await import('../../Web/model.js')
const {translation,replies}=await import('../../Web/phrases.js')
assert.deepEqual(splitLine('La Dra. Peña llegó. ¿Podés venir? ¡'),['La Dra. Peña llegó.','¿Podés venir?'])
assert.deepEqual(splitLine('El precio es 3.50 euros.'),['El precio es 3.50 euros.'])
assert.deepEqual(splitLine('Hola, buenos días. Me di cuenta de que tenías razón. ¿Cómo estás?'),['Hola, buenos días.','Me di cuenta de que tenías razón.','¿Cómo estás?'])
const long='Si querés podemos ir a la plaza y después podemos tomar algo en el café que está al lado del parque.'
assert.deepEqual(sentencesOf('Hola. La Dra. Peña llegó, ¿podés venir? Sí'),['Hola.','La Dra. Peña llegó, ¿podés venir?','Sí'])
assert.deepEqual(sentencesOf(long),[long])
{
 // A growing sentence without a full stop never regroups its beginning.
 const words=(long.slice(0,-1)+' ').repeat(6).trim().split(' ');let old=[]
 for(let n=1;n<=words.length;n++){const now=sentencesOf(words.slice(0,n).join(' '));assert.deepEqual(now.slice(0,old.length-1),old.slice(0,-1));assert(now.every(x=>x.length<270));old=now}
 assert.equal(old.join(' '),words.join(' '))
 const s=new Steady(),seen=['Me','Me di','Me di cuenta','Me di cuanta de','Me di cuenta de que','Me di cuenta de que tenías…'].map(x=>s.take(x))
 assert.deepEqual(seen,['Me','Me','Me di','Me di','Me di','Me di cuenta de que'])
 assert.equal(s.settle(),'Me di cuenta de que tenías');assert.equal(s.take(''),'')
 assert(sameTurn(4,5.2,100));assert(!sameTurn(4,7,100));assert(!sameTurn(4,5,900));assert(!sameTurn(NaN,5,0))
}
const grouped=captionRows(long,24)
assert.equal(sentenceAt(grouped,0).last,false)
assert.equal(sentenceAt(grouped,grouped.length-1).whole,long)
assert.deepEqual(sentenceAt([{text:'Hola'}],0),{whole:'Hola',last:true})
const parts=splitLine(long)
assert(parts.every(x=>x.length<=58&&x.split(' ').length<=10))
assert.equal(parts.join(' '),long)
const map=new Map([['razón',{meaning:'смысл',level:3}]])
assert.equal(blocks('tenías razón',dict,map,'Из словаря')[1].key,'razón')
assert.equal(blocks('tenías razón',dict,map,'Незнакомые').length,2)
assert.equal(blocks('tenías razón',dict,map,'Под словами').length,1)
assert.equal(answerFeedback('se','sé'),'Проверь знак ударения или диерезис')
assert.equal(answerFeedback('año','ano'),'Сравни с ответом')
assert.equal(answerFeedback('SÉ.','sé'),'Верно')
assert.equal(translation('¿Podés hablar más despacio?'),'Можно помедленнее?')
assert.equal(translation('No tengo sed.'),undefined)
assert.equal(replies('счет','Общение')[0].es,'La cuenta, por favor.')
for(const [wrong,correct] of [['Yo habla español','Yo hablo español'],['Nosotras quiere comer','Nosotras queremos comer'],['Yo vas al centro','Yo voy al centro'],['Yo no puede','Yo no puedo'],['Yo viene','Yo vengo'],['Nosotros dice','Nosotros decimos'],['Yo hace','Yo hago'],['Nosotros vivo acá','Nosotros vivimos acá']]){
 assert.equal(suggestion(wrong).correction,correct)
 assert.equal(suggestion(correct),undefined)
}
for(const ok of ['Yo. Habla con Ana.','No sé.','Vos tenés hambre.','¡Vos podés!','Vos decís eso.','Soy 999 años.'])assert.equal(suggestion(ok),undefined)
const early={level:1,scheduled:true,due:1000}
gradeWord(early,'easy',100)
assert.equal(early.level,1)
gradeWord(early,'easy',1000)
assert.equal(early.interval,5)
assert.equal(early.level,3)
const lesson1={due:0},lesson2={due:80},w1={scheduled:false},w2={scheduled:true,due:20},w3={scheduled:true,due:120}
assert.deepEqual(daily({lessons:[lesson1,lesson2],words:[w1,w2,w3]},100),[lesson2,w2,lesson1])
const fresh=new Transcript()
fresh.take([{type:'commit',words:[word]},{type:'partial',open:[next],tail:[]}])
assert.equal(fresh.take([{type:'partial',open:[word],tail:[]}]).draft,'Hola')
assert.equal(fresh.take([{type:'partial',open:[],tail:[]}]).draft,'')
console.log('PASS · phrase boundaries, adaptive hints, repetitions, additional verbs, voseo, practice and offline replies')
const {recallFeedback,wordResults}=await import('../../Web/model.js')
const cafe={key:'café',meaning:'кофе · кафе',favorite:true,level:2,hits:2}, hello={key:'hola',meaning:'привет; здравствуйте',level:4,hits:7}, people={key:'jóvenes',meaning:'молодые люди',lemma:'joven',level:2,scheduled:false}
assert.equal(recallFeedback('Cafe',cafe,true),'Проверь знак ударения или диерезис')
assert.equal(recallFeedback('Здравствуйте!',hello,false),'Верно')
assert.deepEqual(wordResults([hello,cafe,people],'кафе cafe',true,'Все слова','Частые'),[cafe])
assert.deepEqual(wordResults([cafe,people,hello],'',false,'Мой словарик','Частые'),[hello,cafe])
assert.deepEqual(wordResults([hello,cafe,people],'joven',false,'Ещё учу','Частые'),[people])
console.log('PASS · word directions, accent hints, recall and dictionary scopes')
for(const [text,first] of [['¿Tomamos café?','выпьем кофе'],['No tengo tiempo.','у меня нет времени'],['No voy a poder.','я не смогу'],['¿Me lo podés escribir?','можешь мне это написать']]){
 const gs=blocks(text,dict,new Map())
 assert.equal(gs.length,1)
 assert.equal(gs[0].meaning.split(' · ')[0],first)
}
assert.equal(blocks('A veces no tengo tiempo.',dict,new Map())[1].key,'no tengo tiempo')
assert.equal(blocks('No. Tengo tiempo.',dict,new Map())[0].key,'no')
assert.equal(dict['querés'][0],'querer')
console.log('PASS · daily phrases, negation, context and infinitives')
const validLesson={topic:'Saber',correction:'Yo no sé dónde está.',note:'От первого лица',prompt:'Yo ___ leer.',answer:'sé'}
assert.equal(parseLesson(JSON.stringify(validLesson),source).questions[1][1],'sé')
for(const sample of ['null','oops',...[{prompt:'___ y ___'},{answer:'_'},{prompt:'____ a'},{correction:'...'}].map(o=>JSON.stringify({...validLesson,...o}))]){
  assert.throws(()=>parseLesson(sample,source),/ИИ не вернул/)
}
console.log('PASS · validate exercise format and single blank')

{
// Schema 2: migration from version 1 and per-language study files.
const {migrate,SCHEMA,empty:blank}=await import('../../Web/storage.js')
const {studyFile,previewStudy}=await import('../../Web/transfer.js')
const v1={version:1,words:[{key:'hola',meaning:'привет',level:0,due:0}],chats:[{id:'c',date:1,movie:false,rows:[]}],lessons:[{id:'l',row:'r',chat:'c',source:'Yo no sabe.',questions:[['Yo no ___.','sé']]}],mode:'Под словами',timing:false,font:21,ai:{url:'http://localhost:11434/v1/chat/completions',model:'m'}}
const v2=migrate(v1)
assert.equal(SCHEMA,2);assert.equal(v2.version,2);assert.equal(v2.language,'es')
assert.equal(v2.words[0].lang,'es');assert.equal(v2.chats[0].lang,'es');assert.equal(v2.lessons[0].lang,'es')
assert.equal(v2.ai.preset,'ollama');assert.equal(v2.ai.enabled,true)
assert.equal(v1.words[0].lang,undefined)
assert.throws(()=>migrate({version:0}))
assert.throws(()=>migrate({...v1,words:null}))
const mixed=blank()
mixed.words.push({key:'hola',lang:'es',meaning:'привет',level:0,due:0},{key:'hola',lang:'pt',meaning:'привет',level:0,due:0},{key:'house',lang:'en',meaning:'дом',level:0,due:0})
const file=JSON.parse(studyFile(mixed,true,false))
assert.equal(file.version,2);assert.deepEqual(file.entries.map(e=>e.language),['es','pt','en'])
assert.deepEqual(previewStudy(blank(),file).words.map(w=>w.lang),['es','pt','en'])
assert.deepEqual(previewStudy(mixed,file).words,[])
const old={version:1,sourceLanguage:'es',translationLanguage:'ru',entries:[{word:'hola',translation:'привет'}]}
assert.equal(previewStudy(blank(),old).words[0].lang,'es')
assert.throws(()=>previewStudy(blank(),{...file,entries:[{word:'x',translation:'y',language:'??'}]}))
const {checkDictionary}=await import('../../Web/packs.js')
assert.deepEqual(checkDictionary({habla_dictionary:1,from:'es',to:'ru',entries:{Lima:['Lima','Лима'],lima:['lima','лайм']}}).entries.lima,['Lima','Лима · лайм'])
assert.throws(()=>checkDictionary({habla_dictionary:1,from:'es',to:'ru',entries:{Lima:['Lima','Л'.repeat(600)],lima:['lima','лайм']}}))
assert.equal(checkDictionary({habla_dictionary:1,from:'fr',to:'ru',entries:{'Bonjour':['bonjour','привет']}}).entries.bonjour[1],'привет')
for(const bad of [{},{habla_dictionary:1,from:'fr',to:'en',entries:{a:['a','b']}},{habla_dictionary:1,from:'fr',to:'ru',entries:{a:'b'}},{habla_dictionary:1,from:'FR!',to:'ru',entries:{a:['a','b']}}])assert.throws(()=>checkDictionary(bad))
console.log('PASS · schema 1 → 2 migration, study file v2 with languages, v1 as es, custom dictionary format')

// Regression checks for legacy imports, uncommon locale tags and dictionary limits.
assert.equal(previewStudy(blank(),{...old,sourceLanguage:undefined}).words[0].lang,'es')
assert.equal(previewStudy(blank(),{...old,entries:[{...old.entries[0],language:'en'}]}).words[0].lang,'es')
assert.throws(()=>previewStudy(blank(),{...file,sourceLanguage:'??'}))
assert.equal(previewStudy(blank(),{...old,version:2,sourceLanguage:undefined}).words[0].lang,'es')
assert.equal(previewStudy(blank(),{...old,version:2,sourceLanguage:'pt-BR'}).words[0].lang,'pt-BR')
assert.equal(previewStudy(blank(),{...old,version:2,sourceLanguage:'zh-hant-tw'}).words[0].lang,'zh-hant-tw')
const reports=[]
const legacyWords=['zh-hant-tw','bad--tag','es'].map(lang=>({...mixed.words[0],lang}))
legacyWords.push({...mixed.words[0],meaning:'я'.repeat(601)})
const exported=studyFile({words:legacyWords},true,false,msg=>reports.push(msg))
assert.deepEqual(JSON.parse(exported).entries.map(e=>e.language),['zh-hant-tw','es'])
assert.match(reports[0],/2/)
for(const locale of ['pt_br','xy_123456789012']){
 assert.equal(wordResults(mixed.words,'',false,'Все слова','По алфавиту',locale).length,3)
}
assert.throws(()=>checkDictionary({habla_dictionary:1,from:'fr',to:'ru',entries:{a:['a','я'.repeat(601)]}}))
console.log('PASS · Spanish legacy defaults, locale fallback and study limits')
}
{
 // One list of quiet words for both clients.
 const pick=s=>Object.fromEntries([...s.matchAll(/^\s+"?(es|en|it|pt)"?:\s*['"](a [^\n]*?)['"],?(?:pt|\}|\s*$)/gm)].map(m=>[m[1],m[2]]))
 const web=pick(readFileSync('Web/hints.js','utf8')),mac=pick(readFileSync('App/CaptionLayout.swift','utf8'))
 assert.equal(Object.keys(web).length,4);assert.deepEqual(mac,web)
 const {fit,isQuiet,plain}=await import('../../Web/hints.js')
 assert(isQuiet('de','es')&&!isQuiet('casa','es')&&!isQuiet('de','fr'))
 assert.deepEqual(['мед. волчанка','устар. прямой','мед., хим. проба','неисч. время [1]','дом','т. е.','перен.'].map(plain),['волчанка','прямой','проба','время','дом','т. е.','перен.'])
 // Hints never overlap, never leave the line and always touch their word.
 for(let seed=1;seed<400;seed++){
   let x=0,r=seed;const next=n=>(r=(r*1103515245+12345)&0x7fffffff)%n
   const slots=Array.from({length:1+next(6)},()=>{const w=12+next(80),s={left:x,right:x+w,want:10+next(150)};x+=w+5;return s})
   const width=Math.max(x,120),at=fit(slots,width);let edge=-Infinity
   at.forEach((o,i)=>{if(!o)return;const c=(slots[i].left+slots[i].right)/2
     assert(o.left>=-.5&&o.left+o.width<=width+.5&&o.left>=edge-.5&&o.left<=c+1&&o.left+o.width>=c-1);edge=o.left+o.width})
   assert(at.some(Boolean))
 }
 console.log('PASS · quiet words match Mac, hints never overlap or leave their word')
}

{
 const {commonMistake,suggestion}=await import('../../Web/model.js')
 const rows=JSON.parse(readFileSync('Tests/grammar.json'))
 for(const [said,right] of rows)assert.equal(suggestion(said)?.correction??null,right,said)
 assert(commonMistake('Voy comer.').questions[1][1])
 console.log('PASS · common learner mistakes, no alarm on correct phrases · '+rows.length)
}

{
 const {wordPair}=await import('../../Web/packs.js')
 for(const [lang,checks] of Object.entries({
   es:{escribirle:'ему, ей',leyéndolo:'читать',alcanzarla:'догнать её'},
   en:{an:'артикль',these:'эти',whom:'кого',whose:'чей'},
   it:{della:'di + la',gli:'артикль','dell’acqua':'вода',"l'amico":'друг'},
   pt:{uma:'артикль',as:'артикль',dos:'de ',sim:'да','comprá-lo':'купить','dizer-lhe':'сказать'}
 })){
   const dict=JSON.parse(readFileSync('Data/dict/'+lang+'-ru.json'))
   for(const [k,s] of Object.entries(checks))assert(wordPair(dict,lang,k)?.[1].includes(s),lang+' '+k)
   if(lang==='en')assert.equal(wordPair(dict,lang,'clam')[1],'двустворчатый моллюск')
   assert.equal(wordPair(dict,lang,'zzzzzzzz'),null)
 }
 assert.deepEqual(wordPair({tree:['tree','дерево']},'en',"tree’s"),['tree',"tree — дерево · 's — принадлежность или is / has"])
 assert.equal(wordPair({"l'amico":['amico','свой вариант']},'it',"l'amico")[1],'свой вариант')
 console.log('PASS · common words, clitics, elisions and exact overrides in four languages')
}
