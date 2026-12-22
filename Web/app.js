import {center,rounds,prompts,control,VoiceEngine,installVoice,readyVoice,owner,saveOwner,rememberOwner,removeVoice,collect} from './voices.js'
import {categories,replies,translation} from './phrases.js'
import {studyFile,previewStudy,withStudy} from './transfer.js'
import {Capture,preheat,discardWarm,WorkerTiming} from './audio.js'
import {isQuiet,plain,place,placeAll} from './hints.js'
import {wordResults,recallFeedback,daily,answerFeedback,empty,normalize,fold,id,blocks,levels,suggestion,review,gradeWord,mark,removeChat,sentencesOf,Steady,sameTurn,sentenceAt,parseLesson} from './model.js'
import {Phrases} from './phrasing.js'
import * as storage from './storage.js'
import * as packs from './packs.js'
import {provider,presets,configure as aiSettings,teacherPrompt,inspectPrompt} from './provider.js'
const $=s=>document.querySelector(s), app=$('#app'), sheet=$('#sheet'), panel=$('#panel')
const h=value=>String(value??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))
const paths={
 books:'M3 4v16 M7 4v16 M11 4v16 M15 4l5 16',
 copy:'M8 8h12v13H8zM4 16H3V3h12v1',
 micOff:'M3 3l18 18M9 5a3 3 0 0 1 6 0v6M9 9v2a3 3 0 0 0 4 3M5 10v2a7 7 0 0 0 12 5M19 13v-3M12 19v3M8 22h8',
 lock:'M5 10h14v11H5zM8 10V7a4 4 0 0 1 8 0v3M12 14v3',
 reply:'M3 4h18v13H9l-5 4v-4H3zM7 9h10M7 12h7',
 dialog:'M3 10v4 M7.5 6v12 M12 3v18 M16.5 7v10 M21 10v4',
 history:'M3 11a9 9 0 1 1 2 7 M3 5v6h5 M12 7v5l4 2',
 words:'M12 6Q7 3 2 5v14q5-2 10 1 5-3 10-1V5q-5-2-10 1v14',
 study:'M2 9l10-5 10 5-10 5L2 9 M6 11v6q6 5 12 0v-6 M22 9v8',
 ai:'M10 4q1 8 8 9-7 1-8 9-1-8-8-9 7-1 8-9 M19 2v6 M16 5h6',
 mic:'M9 5a3 3 0 1 1 6 0v7a3 3 0 1 1-6 0z M5 10v2a7 7 0 0 0 14 0v-2 M12 19v3 M9 22h6',
 gear:'M12 8.6a3.4 3.4 0 1 0 0 6.8 3.4 3.4 0 0 0 0-6.8zM10.3 2.8h3.4l.5 2.6 1.9 1.1 2.5-.9 1.7 3-2 1.7v2.2l2 1.7-1.7 3-2.5-.9-1.9 1.1-.5 2.6h-3.4l-.5-2.6-1.9-1.1-2.5.9-1.7-3 2-1.7v-2.2l-2-1.7 1.7-3 2.5.9 1.9-1.1z',
 share:'M12 15V3M8 6.5L12 3l4 3.5M7 10H5v11h14V10h-2',
 close:'M6 6l12 12M6 18L18 6', next:'M9 6l6 6-6 6',back:'M15 6l-6 6 6 6',
 play:'M7 4l12 8-12 8z',pause:'M8 5v14M16 5v14',stop:'M5 5h14v14H5z',plus:'M5 12h14M12 5v14',
 save:'M6 4h12v17l-6-4-6 4z',down:'M12 3v13m-5-5 5 5 5-5M4 17v4h16v-4',
 pen:'M4 16l13-13 4 4L8 20l-5 1zM14 6l4 4',film:'M3 5h13v14H3zM16 10l6-4v12l-6-4',
 expand:'M7 10l5 5 5-5',
 check:'M4 12l5 5L20 6',send:'M3 4l18 8-18 8 4-8zM7 12h14',type:'M4 6V4h16v2M12 4v16m-4 0h8'
}
function icon(name){return '<svg aria-hidden="true" viewBox="0 0 24 24"><path d="'+paths[name]+'"/></svg>'}
function btn(action,label,cls='secondary',symbol='',value=''){
 return '<button class="'+cls+'" data-a="'+action+'" data-v="'+h(value)+'" aria-label="'+h(label)+'">'+(symbol?icon(symbol):'')+(cls==='icon'?'':h(label))+'</button>'
}
function item(action,title,desc,symbol,value=''){
 return '<button class="item" data-a="'+action+'" data-v="'+h(value)+'">'+icon(symbol)+'<span class="grow"><strong>'+h(title)+'</strong><small>'+h(desc)+'</small></span>'+icon('next')+'</button>'
}
// A round control with its name underneath, as in Phone and Voice Memos.
const round=(action,label,symbol,cls='')=>'<button class="round '+cls+'" data-a="'+action+'"><span class="disc">'+icon(symbol)+'</span>'+h(label)+'</button>'
const options=(values,active)=>values.map(v=>'<option '+(v===active?'selected':'')+'>'+h(v)+'</option>').join('')
const input=(key,title,value='',type='text')=>'<label>'+h(title)+'<input id="'+key+'" type="'+type+'" autocomplete="off" value="'+h(value)+'"></label>'
const title=(name,extra='')=>'<div class="title spread"><h1>'+h(name)+'</h1>'+extra+'</div>'
const date=ms=>new Date(ms).toLocaleString('ru',{day:'numeric',month:'short',hour:'2-digit',minute:'2-digit'})
const field=id=>$('#'+id)?.value.trim()||''
let timer
function notify(text){
  if(sheet.open){$('#problem').textContent=text;return}
  const t=$('#toast'); t.textContent=text;t.hidden=false;clearTimeout(timer);timer=setTimeout(()=>t.hidden=true,3500)
}
// A word card over a running conversation keeps the conversation visible.
let peek=false,resume=false
function modal(name,content){
 $('#toast').hidden=true
 panel.innerHTML='<div class="spread"><h2>'+h(name)+'</h2>'+btn('close','Закрыть','icon','close')+'</div><div class="stack">'+content+'<p role="alert" class="error" id="problem"></p></div>'
 sheet.classList.toggle('peek',peek);peek=false
 if(!sheet.open)sheet.showModal()
 placeAll(panel);phraseAll(panel)
 sheet.scrollTop=0
}
// Learning data: IndexedDB schema 2 with migrations (storage.js).
let db=await storage.load()
let blocked=storage.status.readOnly
let partialPack=[],catalogPending=true,changingPack=false
const readActions=new Set('close settings packs applyUpdate checkUpdate lookup expression chooseEnd endAt favorites moreWords export transfer exportStudy openHistory latest historyBack scope prevRows nextRows nextMatch prevMatch tab'.split(' '))
let personal=new Map(), dict={}, dictNames=[], dictState='loading', pack=false, offline=false, downloading=null
let catalog=null, build=null, lang=db.language||'es', recogniser=null, needed=[], noModel=false, engineStale=false
// Words, chats and lessons carry lang. Views below show the current language.
const myWords=()=>db.words.filter(w=>(w.lang||'es')===lang)
const myLessons=()=>db.lessons.filter(l=>(l.lang||'es')===lang)
const myChats=()=>db.chats.filter(c=>(c.lang||'es')===lang)
function index(){personal=new Map(myWords().map(w=>[w.key,w]))}
index()
const failedSave='Не удалось сохранить данные. Проверь место и доступ к хранилищу.'
function banner(){
 const el=$('#storage');el.textContent=storage.status.readOnly?'Только чтение. '+storage.status.message:failedSave;el.hidden=!blocked
 // The page starts below the message, so it never covers a button.
 if(blocked)document.documentElement.style.setProperty('--banner',el.offsetHeight+'px')
 else document.documentElement.style.removeProperty('--banner')
}
function save(){
 index()
 if(storage.status.readOnly){blocked=true;banner();return}
 storage.save(db).then(()=>{if(blocked){blocked=false;banner()}}).catch(()=>{blocked=true;banner()})
}
document.body.insertAdjacentHTML('afterbegin','<div id="storage" role="alert" hidden></div>')
document.body.insertAdjacentHTML('beforeend','<div id="update" role="status" hidden><span>Доступна новая версия</span><button data-a="applyUpdate">Обновить</button></div>')
banner()
// Theme: follows the device until the person picks one. index.html repeats
// the choice before the first paint, so a dark screen never flashes white.
const themes=[['auto','Как в системе'],['light','Светлая'],['dark','Тёмная']]
const systemDark=matchMedia('(prefers-color-scheme: dark)')
const isDark=()=>db.theme==='dark'||db.theme!=='light'&&systemDark.matches
function applyTheme(){
 $('#library')?.classList.toggle('dark',isDark())
 document.documentElement.classList.toggle('dark',isDark())
 try{localStorage.setItem('habla-theme',db.theme)}catch{}
 status()
}
systemDark.addEventListener('change',applyTheme)
// Phrases for demo and the welcome screen. Languages without them still work.
const LANG_UI={
 es:{accents:'áéíóúüñ',sample:'Me di cuenta de que tenías razón.',hello:'¿Hablamos?',watch:'¿Vemos algo?',topic:'¿De qué hablamos hoy?',
   demo:['Hola, ¿cómo estás?','¿Podés hablar un poco más despacio?','Me di cuenta de que tenías razón.','¿Tenés tiempo para tomar un café?'],
   topics:['Закажем кофе в Буэнос-Айресе','Собеседование на испанском','Потренируем формы с vos'],manual:'Yo no sabe dónde está.'},
 en:{accents:'',sample:'I realized that you were right.',hello:'Shall we talk?',watch:'Shall we watch something?',topic:'What shall we talk about today?',
   demo:['Hello, how are you?','Could you speak a little more slowly?','I realized that you were right.','Do you have time for a coffee?'],
   topics:['Закажем кофе в Лондоне','Собеседование на английском','Расскажу о своём дне'],manual:'She don\'t know where it is.'},
 it:{accents:'àèéìòù',sample:'Mi sono reso conto che avevi ragione.',hello:'Parliamo?',watch:'Guardiamo qualcosa?',topic:'Di cosa parliamo oggi?',
   demo:['Ciao, come stai?','Puoi parlare un po\' più lentamente?','Mi sono reso conto che avevi ragione.','Hai tempo per un caffè?'],
   topics:['Закажем кофе в Риме','Собеседование на итальянском','Расскажу о своём дне'],manual:'Io non sa dove è.'},
 pt:{accents:'áâãàçéêíóôõú',sample:'Percebi que você tinha razão.',hello:'Vamos conversar?',watch:'Vamos assistir algo?',topic:'Sobre o que vamos falar hoje?',
   demo:['Olá, tudo bem?','Você pode falar um pouco mais devagar?','Percebi que você tinha razão.','Você tem tempo para um café?'],
   topics:['Закажем кофе в Лиссабоне','Собеседование на португальском','Расскажу о своём дне'],manual:'Eu não sabe onde está.'}
}
const ui=()=>LANG_UI[lang]||{accents:'',sample:'',hello:'',watch:'',topic:'',demo:[],topics:['Расскажу о своём дне'],manual:''}
const allLanguages=()=>packs.languages(catalog,db.packs)
const langInfo=(code=lang)=>allLanguages().find(l=>l.code===code)||{code,name:packs.languageName(code),native:code,features:[]}
const has=feature=>(langInfo().features||[]).includes(feature)
const pair=()=>lang.toUpperCase()+' → RU'
const ai=()=>provider(db.ai)
const allSections={dialog:'Диалог',books:'Книги',history:'История',words:'Словарь',study:'Практика',ai:'С ИИ'}
const sections=()=>Object.entries(allSections).filter(([k])=>k!=='ai'||ai().ready)
// Stored value, the button, the choice, what it does.
const modes=[['Под словами','Под словами','Перевод под словами','Слова и устойчивые выражения'],['По фразам','Под фразой','Перевод под фразой','Одна строка со смыслом всей фразы'],
 ['Незнакомые','Незнакомые','Только незнакомые','Слова с уровнем «Знаю» остаются без подписи'],['Оригинал','Без перевода','Без перевода','Коснись слова, чтобы узнать значение'],
 ['По одному слову','По слову','Каждое слово отдельно','Без объединения в выражения'],['Из словаря','Из словаря','Только из моего словаря','Слова, которые ты сохраняешь']]
const modeName=(i=2)=>(modes.find(m=>m[0]===db.mode)||modes[0])[i]
const plural=(n,one,few,many)=>n+' '+(n%10===1&&n%100!==11?one:n%10>1&&n%10<5&&(n%100<12||n%100>14)?few:many)
const lines=n=>plural(n,'реплика','реплики','реплик')
const langLower=(code=lang)=>langInfo(code).name.toLowerCase()
let page='dialog',movie=db.movie===true,active=null,capture=null,state='idle',draft='',demoTimer,actingDemo=false,follow=true,detail,selected,role,lessonSelected,task,tab='Сегодня',key='',chat=[],request,aiDraft='',aiSource,wordFilter='',favorites=false,query=''
$('#gear').innerHTML=icon('gear')
const current=()=>db.chats.find(c=>c.id===detail)
const row=()=>current()?.rows.find(r=>r.id===selected)
const saved=key=>personal.get(key)
const label=()=>({idle:'',loading:'Подготовка',live:'Микрофон',paused:'Пауза',demo:'Демо',ending:'Завершение'})[state]
function status(){
 showUpdate()
 const here=page==='dialog'
 $('body').classList.toggle('reading',here)
 document.documentElement.classList.toggle('cinema',here&&movie)
 $('body').classList.toggle('listening',here&&!!active)
 $('meta[name=theme-color]').content=here&&movie?'#09121d':isDark()?'#17212b':'#f0f4f8'
 $('#lang').innerHTML=badge(lang)+icon('expand')
 $('#lang').setAttribute('aria-label','Изучаемый язык · '+langInfo().name)
 $('#lang').hidden=!!active
 $('#status').hidden=!active||here
 $('#status').textContent=label()
}
function navigate(to){
 $('#toast').hidden=true
 if(to==='ai'&&!ai().ready)to='dialog'
 if(page==='dialog'&&active)follow=true
 sheet.close();page=to;detail=null;wordFilter='';query='';task=null;render();window.scrollTo(0,0)
 if(to==='dialog')resumeUpdates()
}
async function library(){
 const old=$('#library')
 if(old?.lang===lang)return
 const host=document.createElement('div')
 host.id='library';host.lang=lang;host.classList.toggle('dark',isDark())
 app.replaceChildren(host)
 try{
   const store=await storage.library()
   await window.mountBooks(host,{...store,list:store.metadata,lang:host.lang,
     async lookup(key){
       if(catalogPending)await startup
       if(dictState==='loading')await dictionaryLoaded
       const word=saved(key)
       const pair=packs.wordPair(dict,lang,key)
       return {meaning:word?.meaning||pair?.[1]||phrase(key)||'',lemma:word?.lemma||pair?.[0],
         scheduled:!!word?.meaning&&word.scheduled!==false}
     },
     fallback:wordFallback,
     packs:packsPanel,
     async word(key,meaning){
       if(storage.status.readOnly||changingPack||host.lang!==lang)throw Error('Словарь сейчас недоступен.')
       const old=saved(key)
       const value=old?{...old,meaning,scheduled:true}:
         {key,lang,lemma:packs.wordPair(dict,lang,key)?.[0]||key,level:0,meaning,due:0,favorite:false,scheduled:true,hits:1}
       if(old)db.words[db.words.indexOf(old)]=value
       else db.words.unshift(value)
       index()
       try{await storage.save(db)}catch{
         const i=db.words.indexOf(value)
         if(i>=0)db.words.splice(i,1,...(old?[old]:[]))
         index();throw Error(failedSave)
       }
     }
   })
 }catch{host.textContent='Не удалось открыть библиотеку. Проверь доступ к хранилищу.'}
}
function render(){
 status()
 document.documentElement.style.setProperty('--font',db.font+'px')
 $('nav').innerHTML='<div>'+sections().map(([k,v])=>btn(k,k==='dialog'&&movie?'Кино':v,k===page?'active':'',k==='dialog'&&movie?'film':k)).join('')+'</div>'
 app.classList.toggle('books',page==='books')
 if(page==='books'){library();return}
 app.innerHTML=({dialog:dialogPage,history:historyPage,words:wordsPage,study:studyPage,ai:aiPage})[page]()
 if(page==='dialog'&&active){
   const f=$('#feed')
   f.addEventListener('wheel',()=>freeze(),{passive:true})
   f.addEventListener('touchmove',()=>freeze(),{passive:true})
   f.addEventListener('keydown',e=>{if(['ArrowUp','PageUp','Home'].includes(e.key))freeze()})
   updateFeed(true)
 }else{placeAll(app);phraseAll(app)}
}
// Rotation and late fonts change the free space under the words.
let resized
addEventListener('resize',()=>{cancelAnimationFrame(resized);resized=requestAnimationFrame(()=>{if(blocked)banner();placeAll(document)})})
document.fonts?.ready.then(()=>placeAll(document))
function freeze(){
 if(!active||page!=='dialog')return
 follow=false
 const b=$('[data-a=return]')
 if(b)b.hidden=false
}
function shortHint(meaning){
 if(meaning.includes('артикль'))return ''
 return plain(meaning).split(/ · |; |, /)[0].replace(/\s+\(местоимение [^)]+\)$/u,'').trim()
}
function token(g){
 const visible=db.mode!=='Оригинал'&&db.mode!=='По фразам'&&(db.mode!=='Из словаря'||g.saved)&&(db.mode==='Под словами'||db.mode==='По одному слову'||(g.saved?.level||0)<3)
 const quiet=g.words.length===1&&!g.saved&&isQuiet(g.key,lang)
 const hint=shortHint(g.meaning),gloss=visible&&!quiet&&hint.length<=38?hint:''
 const words=g.words.map(w=>'<span class="w"><button data-a="lookup" data-v="'+h(normalize(w))+'" data-group="'+h(g.key)+'">'+h(w)+'</button></span>').join('')
 return '<span class="token">'+words+(gloss?'<small lang="ru" data-group="'+h(g.key)+'">'+h(gloss)+'</small>':'')+'</span>'
}
let localKeys=new Set()
const knownPhrase=text=>{
 const key=normalize(text)
 return saved(key)?.meaning||phrase(text)||(!/[¿?]/u.test(text)||localKeys.has(key)?dict[key]?.[1]:undefined)
}
let mt=null,mtReady=false,mtFailed=false,mtHave=new Set()
// Reuse the phrase worker. A lookup outside phrase mode leases it briefly.
let releaseWordEngine
function phrasing(forWord=false){
 const on=mtReady&&!mtFailed&&(forWord||db.mode==='По фразам')
 if(!on){mt?.close();mt=null;return null}
 return mt??=new Phrases(packs.translatorFor(lang,catalog).files,()=>{mt=null;mtFailed=true;refresh();notify('Не хватило памяти для перевода фраз. Субтитры продолжаются.')})
}
Phrases.prototype.hold=()=>capture?.pending>18
async function wordFallback(text){
 const code=lang
 if(catalogPending)await startup
 if(dictState==='loading')await dictionaryLoaded
 if(code!==lang)return {}
 const known=saved(text)?.meaning||packs.wordPair(dict,code,text)?.[1]
 if(known)return {definition:known}
 if(!mtReady&&dictState==='missing')return {hint:'Для этого языка нужен словарь.',packs:true}
 if(!mtReady){
   if(!packs.translatorFor(code,catalog))return {hint:'В словаре нет перевода. Можно добавить свой словарь.',packs:true}
   return {hint:'Для слов вне словаря установи пакет «Переводит фразы».',packs:true}
 }
 const unavailable={hint:'Не удалось получить перевод на устройстве.'}
 let timer,engine
 try{
   clearTimeout(releaseWordEngine)
   engine=phrasing(true)
   if(!engine)return unavailable
   const value=engine.get(text)||await new Promise(resolve=>{
     timer=setTimeout(()=>resolve(''),15000)
     engine.want(text,resolve)
   })
   if(code!==lang||!/[а-яё]/i.test(value)||value.length>600)return unavailable
   return {translation:value}
 }catch{return unavailable}
 finally{
   clearTimeout(timer)
   if(engine&&db.mode!=='По фразам')releaseWordEngine=setTimeout(()=>{
     if(mt===engine&&db.mode!=='По фразам'){mt.close();mt=null}
   },20000)
 }
}
// Reserve the line first, fill it later. A long reply gets two lines.
function phraseLine(node,text,draft=false){
 node.sentence=text
 let el=node.querySelector('.phraseHint')
 const known=db.mode==='По фразам'&&knownPhrase(text),engine=phrasing()
 if(!text||(!known&&!engine)){el?.remove();return}
 const body=node.querySelector('.text')
 if(!el){el=document.createElement('span');el.className='phraseHint';el.lang='ru';body.after(el)}
 // Room for the translation comes from the length of the sentence, and while
 // the sentence grows the room only grows.
 const size=Math.max(parseFloat(getComputedStyle(node).fontSize)*.6,13)
 let rows=Math.max(1,Math.ceil(text.length*size*.6/Math.max(1,body.clientWidth)))
 const words=t=>t.split(' ').slice(0,2).map(fold).map(w=>w.replace(/[^\p{L}\p{N}]/gu,'')).join(' '),same=el.for&&words(el.for)===words(text)
 if(same&&draft)rows=Math.max(rows,el.rows||1)
 if(el.rows!==rows){el.rows=rows;el.style.setProperty('--rows',rows)}
 const show=line=>{el.of=text;el.for=text;if(el.textContent!==line)el.textContent=line;el.classList.remove('tight');el.classList.toggle('tight',el.scrollHeight>el.clientHeight+1)}
 // Keep the previous translation of the same sentence until the next is ready.
 if(el.of!==text){el.of=null;if(!same){el.textContent='';el.for=text;el.classList.remove('tight')}}
 // Two or three words of a draft are a guess that changes at once.
 if(draft&&text.split(' ').length<4)return
 const ready=known||engine.get(text)
 if(ready!=null){show(ready);return}
 engine.want(text,line=>{if(el.isConnected&&node.sentence===text&&node.contains(el))show(line)},draft)
}
function phraseAll(root){
 if(db.mode==='По фразам')for(const node of root.querySelectorAll('.speech[data-text]')){node.line=node.dataset.text;phraseLine(node,node.dataset.sentence??node.line)}
}
const phrase=text=>has('phrasebook')?translation(text):undefined
function speech(text,{whole=text,last=true}={}){
 return '<div class="speech" data-text="'+h(text)+'" data-whole="'+h(whole)+'" data-sentence="'+h(last?whole:'')+'" lang="'+h(lang)+'">'+'<div class="text">'+blocks(text,dict,personal,db.mode).map(token).join('')+'</div></div>'
}
const viewButton=()=>'<button class="viewPill" data-a="font" aria-haspopup="dialog" aria-label="Вид субтитров · '+h(modeName())+'"><b aria-hidden="true">Аа</b><span>'+h(modeName(1))+'</span>'+icon('expand')+'</button>'
function toolbar(){return '<div class="toolbar">'+languageButton()+viewButton()+'</div>'}
const sample=()=>speech(ui().sample||langInfo().name)
const modeChoice=([value,,name,about])=>'<label class="item choice"><input type="radio" name="mode" value="'+h(value)+'" '+(value===db.mode?'checked':'')+'><span class="grow"><strong>'+h(name)+'</strong><small>'+h(about)+'</small></span></label>'
// Phrase mode needs its own pack. Offer it where the mode is chosen.
function phrasePack(){
 if(db.mode!=='По фразам')return ''
 const t=packs.translatorFor(lang,catalog)
 if(!t)return '<p class="help">Для языка «'+h(langInfo().name)+'» перевода фраз пока нет.</p>'
 if(mtFailed)return '<p class="error">Не хватило памяти для перевода фраз. Закрой другие вкладки и выбери этот вид снова.</p>'
 return mtReady?'':'<p class="help">Установи пакет для перевода предложений и слов вне словаря без сети.</p>'+btn('packGet','Скачать перевод фраз · '+packs.size(bytesOf(t.list.filter(s=>!mtHave.has(s.url)))),'primary','down','t:'+lang)+'<p role="status" class="help" id="packProgress"></p>'
}
function viewPanel(){
 modal('Вид субтитров','<div id="preview">'+sample()+'</div>'+
 '<label>Размер текста<span class="sizes"><span aria-hidden="true">А</span><input type="range" min="17" max="34" id="font" aria-label="Размер текста" value="'+db.font+'"><span aria-hidden="true">А</span></span></label>'+
 '<h3>Перевод</h3><div class="choices">'+modes.slice(0,4).map(modeChoice).join('')+'</div><div class="stack tight" id="phrasePack">'+phrasePack()+'</div>'+
 '<details '+(modes.findIndex(m=>m[0]===db.mode)>3?'open':'')+'><summary>Ещё два вида</summary><div class="choices">'+modes.slice(4).map(modeChoice).join('')+'</div></details>'+
 '<label class="row"><input type="checkbox" id="timing" '+(db.timing?'checked':'')+'><span>Показывать фразу целиком<small>Текст появится чуть позже, зато не будет меняться на ходу</small></span></label>'+
 btn('close','Готово','primary'))
}
const badge=code=>'<b class="badge2" aria-hidden="true">'+h(code.slice(0,3).toUpperCase())+'</b>'
function languageButton(){
 return '<button class="languagePill" data-a="languages" aria-haspopup="dialog" aria-label="Изучаемый язык · '+h(langInfo().name)+'" '+(dictation||state==='ending'?'disabled':'')+'>'+badge(lang)+'<span>'+h(langInfo().name)+'</span>'+icon('expand')+'</button>'
}
// What a language still needs: speech files and its dictionary, as one list.
function missingFor(code){
 const list=[]
 const models=packs.modelsFor(code,catalog,db.packs)
 const has=m=>packState.get((m.cache===packs.USER_MODELS?'u:':'m:')+m.item.id)
 if(models.length){
   if(!packState.get('base'))list.push(packs.engineSpec(build),packs.vadSpec(catalog))
   if(!models.some(has))list.push(models[0])
 }
 const d=packs.dictionaryFor(code,catalog)
 if(d&&!packs.bundled(d,build)&&!packState.get('d:'+d.item.id))list.push(d)
 return list.filter(Boolean)
}
const bytesOf=list=>list.reduce((a,x)=>a+(x.bytes||0),0)
function languageStatus(code){
 if(!catalog||!build?.engine)return 'Проверяю пакеты…'
 if(!packs.modelsFor(code,catalog,db.packs).length)return 'Нет модели речи'
 const list=missingFor(code)
 if(list.length)return 'Нужно скачать '+packs.size(bytesOf(list))
 return packs.dictionaryFor(code,catalog)||db.packs.dictionaries.some(d=>d.from===code)?'Готов · без сети':'Готов · без перевода слов'
}
// A dialect is a small word list that wins over the main dictionary.
function dialectChoice(){
 const list=packs.dialectsFor(lang,catalog)
 if(!list.length)return ''
 const now=db.dialects[lang]||''
 return '<h3>Где говорят</h3><div class="categories" role="group" aria-label="Диалект">'+[['','Не важно'],...list.map(s=>[s.item.id,s.item.name])].map(([id,name])=>'<button data-a="dialect" data-v="'+id+'" class="'+(id===now?'selected':'')+'" aria-pressed="'+(id===now)+'">'+h(name)+'</button>').join('')+'</div><p class="help">Добавит местные слова и выражения. Несколько килобайт.</p>'
}
async function chooseDialect(id){
 const s=packs.dialectsFor(lang,catalog).find(x=>x.item.id===id)
 if(id&&!s)return
 if(s)await packs.download([s])
 db.dialects={...db.dialects,[lang]:id};save()
 await loadDictionary()
 if(sheet.open)languagesPanel()
}
function languagesPanel(){
 const rows=allLanguages().map(l=>'<button class="item choice" role="radio" aria-checked="'+(l.code===lang)+'" data-a="chooseLanguage" data-v="'+h(l.code)+'">'+badge(l.code)+'<span class="grow"><strong>'+h(l.name)+'</strong><small>'+h(languageStatus(l.code))+'</small></span>'+(l.code===lang?icon('check'):'')+'</button>').join('')
 const list=missingFor(lang)
 modal('Какой язык слушаем?',
  (active&&!actingDemo?'<p class="help">Идёт разговор · '+h(langInfo().name)+'. При выборе другого языка он завершится и сохранится в истории.</p>':'')+
  '<div class="choices" role="radiogroup" aria-label="Изучаемый язык">'+rows+'</div>'+
  dialectChoice()+'<p class="help">Перевод на русский. Микрофон при выборе не включается.</p>'+
  (!active&&list.length&&!storage.status.readOnly?btn('prepare',speechLabel(),'primary','down'):'')+
  item('packs','Модели и словари',modelSummary(),'gear'))
}
function modelSummary(){return pack?(recogniser.model.cache===packs.USER_MODELS?recogniser.model.name+' · своя модель':recogniser.model.name)+' · на этом устройстве':'Скачать или добавить свои'}
async function chooseLanguage(code){
 if(code===lang){sheet.close();return}
 if(!allLanguages().some(l=>l.code===code))return
 if(active){nextLanguage=code;sheet.close();stop();return}
 await setLanguage(code)
 if(missingFor(code).length)languagesPanel()
 else{sheet.close();notify('Слушаем '+langLower(code))}
}
let nextLanguage=null
function speechButton(cls){
 if(catalogPending||!catalog||!build?.engine||(!pack&&!noModel&&!needed.length))
   return '<button disabled class="'+cls+'">'+(catalogPending||catalog&&build?.engine?'Проверяю пакеты…':'Каталог недоступен · перезагрузи страницу')+'</button>'
 return btn(pack?'start':noModel?'packs':'prepare',speechLabel(),cls,pack?'mic':noModel?'gear':'down')
}
function speechLabel(){
 if(pack)return movie?'Начать просмотр':'Начать разговор'
 if(noModel)return 'Нет модели речи для языка'
 const list=missingFor(lang),total=bytesOf(list.length?list:needed)
 const words=list.some(x=>x.item.from)
 return (engineStale&&needed.length===1&&!words?'Обновить распознавание':'Скачать '+langLower())+(total?' · '+packs.size(total):'')
}
function dialogPage(){
 const wave=[15,28,50,22,38,65,43,25,48,32,15].map(x=>'<i style="height:'+x+'px"></i>').join('')
 const name=movie?'Кино':'Диалог'
 const sub={idle:'Микрофон выключен',live:'Микрофон включён',demo:'Демо без микрофона',loading:'Подготовка…',paused:'На паузе',ending:'Завершаю…'}[state]
 const top='<div class="dialogTop spread"><div class="grow">'+(active?'<h1 class="hidden">'+name+'</h1>':'<div class="segs switch"><h1 class="hidden">'+name+'</h1>'+btn('talk','Диалог',movie?'':'active','dialog')+btn('cinema','Кино',movie?'active':'','film')+'</div>')+'<div class="micState '+state+'">'+(state==='live'?'<span class="meter" aria-hidden="true"><i></i><i></i><i></i></span>':icon(state==='demo'?'dialog':'micOff'))+'<span id="micLabel">'+sub+'</span></div></div>'+(active?toolbar():'')+btn('settings','Настройки','icon','gear')+'</div>'+(active?'':toolbar())
 const controls=active?
   (actingDemo?btn('stop','Закрыть демо','primary wide'):state==='ending'?'<p class="muted">Завершаю…</p>':
     (has('phrasebook')?round('say','Как сказать?','reply'):'')+
     (state==='live'?round('pause','Пауза','pause','main'):state==='paused'?round('resume','Продолжить','mic','main'):'')+
     round('stop','Завершить','stop','end')):
   speechButton('primary wide')
 const dock='<div class="dock">'+(active?btn('return','К текущей реплике','link','down'):'')+'<div class="shortcuts">'+(has('phrasebook')&&(!active||actingDemo)?btn('say','Как сказать?','link','reply'):'')+(!active&&!movie?btn('manual','Проверить фразу','link','pen'):'')+'</div><div class="controls'+(active&&!actingDemo?' calls':'')+'">'+controls+'</div></div>'
 const latest=myChats().find(c=>!c.studyPhrase&&c.movie===movie)
 const recent=latest?item('latest',movie?'Последний просмотр':'Разобрать последний диалог',date(latest.date)+' · '+lines(latest.rows.length),movie?'film':'history',latest.id):''
 const welcome='<section class="welcome"><div class="wave" aria-hidden="true">'+wave+'</div><h2 lang="'+h(lang)+'">'+h((movie?ui().watch:ui().hello)||langInfo().name)+'</h2><p>'+(movie?'Положи телефон рядом с телевизором. Звук поступает через микрофон.':'Запусти субтитры и коснись слова, чтобы увидеть перевод.')+'</p><div class="privacy">'+icon('lock')+'Аудио не сохраняется</div>'+(ui().demo.length?btn('demo','Демо без микрофона','link','play'):'')+(recent||(ui().sample?'<div class="try">Попробуй перевод</div>'+speech(ui().sample):''))+dictNote()+'</section>'
 return '<div class="dialogScreen">'+top+(active?'<section tabindex="0" aria-label="Субтитры" id="feed"></section>':welcome)+dock+'</div>'
}
function meter(level,pending){
 const el=$('.meter')
 if(!el)return
 el.style.setProperty('--volume',Math.min(1,level*12).toFixed(2))
 const msg=pending>18?'Догоняю речь…':'Микрофон включён'
 if($('#micLabel').textContent!==msg)$('#micLabel').textContent=msg
}
// Keep the same node for a partial and its final form. Only a changed
// semantic group is replaced. An unchanged word keeps focus and hit target.
function patchLine(node,text,force,sentence){
 if(!force&&node.line===text&&node.sentence===sentence){
   // A line confirmed before its draft was translated still needs its own.
   if(db.mode==='По фразам'&&sentence&&!node.classList.contains('draft')&&node.querySelector('.phraseHint')?.of!==sentence)phraseLine(node,sentence)
   return
 }
 let body=node.querySelector('.text')
 if(!body){body=document.createElement('div');body.className='text';node.prepend(body)}
 const groups=blocks(text,dict,personal,db.mode)
 for(let i=0;i<groups.length;i++){
   const g=groups[i],child=body.children[i]
   if(!force&&child?.source===g.source)continue
   if(child)child.outerHTML=token(g)
   else body.insertAdjacentHTML('beforeend',token(g))
   body.children[i].source=g.source
 }
 while(body.children.length>groups.length)body.lastElementChild.remove()
 node.line=text
 place(body)
 phraseLine(node,sentence,node.classList.contains('draft'))
}
const calm=matchMedia('(prefers-reduced-motion: reduce)')
function updateFeed(force=false){
 const f=$('#feed');if(!f||!active)return
 if(!follow)return
 const lines=active.rows.slice(-60)
 const drafts=db.timing?[]:sentencesOf(draft).map(text=>({text}))
 const count=lines.length+drafts.length
 if(!count){
   const hint=state==='loading'?'Запускаю движок…':state==='paused'?'Микрофон выключен':db.timing&&draft?'Жду подтверждения…':'Жду речь · '+langInfo().name+'…'
   if(f.textContent!==hint)f.innerHTML='<p class="waiting">'+hint+'</p>'
   f.firstRow=undefined
 }else{
   const start=active.rows.length-lines.length
   if(f.firstRow==null||f.firstRow>start){
     f.replaceChildren()
     f.committed=0
   }else if(start>f.firstRow){
     const removed=start-f.firstRow
     for(let j=0;j<removed&&f.firstChild;j++)f.firstChild.remove()
     // The stable prefix moves together with the shifted DOM window.
     f.committed=Math.max(0,f.committed-removed)
   }
   f.firstRow=start
   while(f.children.length>count)f.lastChild.remove()
   const first=force?0:Math.max(0,Math.min(f.children.length,lines.length,f.committed||0)-1)
   for(let i=first;i<count;i++){
     let node=f.children[i]
     if(!node){node=document.createElement('div');node.lang=lang;f.append(node)}
     const partial=i>=lines.length
     node.classList.add('speech');node.classList.toggle('draft',partial)
     const rows=partial?drafts:active.rows,index=partial?i-lines.length:start+i
     const {whole,last}=sentenceAt(rows,index)
     node.whole=whole
     patchLine(node,rows[index].text,force,last?whole:'')
   }
   f.committed=lines.length
   // Sentences of one turn are drawn as one bubble.
   // An unclear reply stays where it was said and changes nobody's name.
   const who=[]
   if(voiceRun)for(let i=0;i<count;i++){
     const near=i>0&&(i<lines.length?joined.has(lines[i]):i>lines.length||draftJoins)
     const voice=lines[i]?.voice
     // A separate short «no» may be another person: ask instead of guessing.
     who[i]=voice>=0?voice:near&&(!lines[i]||pendingRows.has(lines[i])||close.has(lines[i]))?who[i-1]:-1
   }
   const joins=i=>i>0&&who[i]===who[i-1]&&(i<lines.length?joined.has(lines[i]):i>lines.length||draftJoins)
   const several=new Set(who.filter(x=>x>0&&x!==OTHER)).size>1
   for(let i=count-1,now=true,named=[];i>=0;i--){
     const node=f.children[i],c=node.classList
     if(voiceRun){
       if(node.dataset.voice!==String(who[i]))node.dataset.voice=who[i]
       let label=node.querySelector('.author')
       if(lines[i])named.push(lines[i])
       if(joins(i))label?.remove()
       else{
         if(!label){label=document.createElement('button');label.className='author';label.dataset.a='author';node.prepend(label)}
         label.dataset.v=lines[i]?.id||'';label.disabled=!lines[i]
         const name=who[i]===0?'Я':who[i]>0?(several&&who[i]!==OTHER?'Собеседник '+who[i]:'Собеседник'):lines[i]?'Кто это?':'Слушаю…'
         if(label.textContent!==name)label.textContent=name
         // A tick means that the person named the voice, no tick is a guess.
         // One name covers the whole bubble, so a guess inside it takes the tick away.
         const sure=!!lines[i]&&who[i]>=0&&named.every(x=>x.pinned)
         if(lines[i])bubbleRows.set(lines[i],named)
         named=[]
         label.classList.toggle('sure',sure)
         label.ariaLabel=name+(who[i]<0?'':sure?', подтверждено':', предположение')
       }
     }
     c.toggle('current',now);c.toggle('joined',joins(i));c.toggle('open',i+1<count&&joins(i+1))
     if(!joins(i))now=false
   }
 }
 if(follow&&!sheet.open&&f.scrollHeight>f.clientHeight){
   const step=f.scrollHeight-f.clientHeight-f.scrollTop
   if(step>1)f.scrollTo({top:f.scrollHeight,behavior:!force&&step<160&&!calm.matches?'smooth':'instant'})
 }
 $('[data-a=return]').hidden=follow
}
const pendingRows=new WeakSet()
// «Someone else» chosen by hand for a reply whose voice was unclear: no cluster.
const OTHER=6
let voiceReady=false,voiceRun=null,voiceSetup=null,enroller=null,vectors=[]
let lengthChoice=6,replacing=false,training=false,passed=false
function trainingForm(saved){
 const step=vectors.length/2,checking=step===lengthChoice-1
 return '<select aria-label="Длительность" id="voiceLength" '+(step?'disabled':'')+'>'+rounds.map(n=>'<option value="'+n+'" '+(lengthChoice===n?'selected':'')+'>'+n/6+' мин · '+n+' шагов</option>').join('')+'</select>'+
 '<p class="help">Говори один по 10 секунд. Если закончишь раньше, продолжай своими словами. Последний шаг проверяет голос отдельно.</p>'+
 '<strong>'+(checking?'Проверка':'Образец')+' · '+(step+1)+' из '+lengthChoice+'</strong><progress style="width:100%" value="'+step+'" max="'+lengthChoice+'"></progress>'+
 '<p style="font-size:19px">'+h(checking?control:prompts[step])+'</p>'+
 '<p class="help">Нажимая кнопку, разрешаешь сохранить числовой профиль в этом браузере. Аудиофайлы не создаются.</p>'+
 btn('trainVoice',checking?'Проверить голос':'Произнести · 10 с','primary','mic')+
 (step||saved?btn('cancelTraining',saved?'Оставить прежний профиль':'Начать заново'):'')
}
const voiceName=v=>v===0?'Я · предположение':v===OTHER?'Собеседник':v>0?'Собеседник '+v:v===-2?'Определяю голос…':'Голос не определён'
function closeSetup(){
 voiceSetup?.abort();voiceSetup=null;enroller?.close();enroller=null;vectors=[];replacing=training=passed=false;lengthChoice=6
}
async function voicePanel(){
 if(active||dictation)return
 const saved=owner()
 modal('Кто говорит','<p id="voiceProgress">Проверяю пакет…</p>')
 voiceReady=await readyVoice().catch(()=>false)
 if(!sheet.open||!$('#voiceProgress'))return
 if(training){modal('Образец голоса',trainingForm(saved)+'<p role="status" class="help" id="voiceProgress"></p>');return}
 modal('Кто говорит',"<p>Habla подписывает реплики в диалоге: твои справа, собеседника слева. Звук не сохраняется и не покидает устройство.</p>"+
 (!voiceReady?btn('getVoice','Скачать и включить · 38 МБ','primary','down')+'<p class="help">Пробная функция, может ошибаться. Настраивать голос не нужно.</p>':
 (passed?'<strong>Проверка пройдена · оба фрагмента совпали.</strong>':'')+
 '<label class="row"><input type="checkbox" id="expVoice" '+(db.experiments.voice?'checked':'')+'>Подписывать реплики</label>'+
 '<ol class="steps"><li>Начни разговор. Говорите по очереди.</li><li>Коснись подписи над своей репликой и выбери «Это я».</li><li>Согласись запомнить голос, и в следующий раз Habla узнает тебя сама.</li></ol>'+
 '<p class="help">Функция пробная: короткие реплики, шум и похожие голоса она может перепутать. Участники разговора должны знать о распознавании. Для разбора ошибок автора подтверждаешь ты.</p>'+
 '<h3>Мой голос</h3><p class="muted">'+(saved?'Запомнен на этом устройстве.':'Пока не запомнен.')+'</p>'+
 btn('retrain',saved?'Записать образец заново':'Записать образец · 1 минута','secondary','mic')+(saved?btn('forgetVoice','Забыть мой голос','link'):''))+
 '<p role="status" class="help" id="voiceProgress"></p>'+(voiceReady||saved?btn('eraseVoice','Удалить пакет и мой голос','danger'):''))
}
async function voiceAction(train){
 if(voiceSetup||active)return
 const ctl=voiceSetup=new AbortController()
 const status=message=>{if(voiceSetup===ctl&&$('#voiceProgress'))$('#voiceProgress').textContent=message}
 const b=$('[data-a='+(train?'trainVoice':'getVoice')+']')
 b.disabled=true
 if($('#voiceLength'))$('#voiceLength').disabled=true
 try{
   if(!train){status('Загружаю модель и проверяю файлы…');await installVoice(ctl.signal);db.experiments={...db.experiments,voice:true};save()}
   else{
     status('Включаю микрофон…')
     const samples=await collect(ctl.signal,status)
     ctl.signal.throwIfAborted()
     status('Проверяю образец…')
     enroller??=new VoiceEngine()
     const pair=[]
     for(const start of [0,80000]){
       pair.push(await enroller.encode(samples.slice(start,start+80000),true))
       ctl.signal.throwIfAborted()
     }
     if(vectors.length/2===lengthChoice-1){
       saveOwner(vectors,pair);ownerEpoch++;passed=true;replacing=training=false;db.experiments={...db.experiments,voice:true};save()
       if(page==="dialog")render()
       vectors=[];enroller.close();enroller=null
     }else{center([...vectors,...pair]);vectors.push(...pair)}
   }
   if(!ctl.signal.aborted)await voicePanel()
 }catch(e){if(!ctl.signal.aborted){status('');notify(e.name==='NotAllowedError'?'Разреши микрофон в настройках сайта.':e.message);if(enroller?.closed)enroller=null}}
 finally{if(voiceSetup===ctl){voiceSetup=null;if(!vectors.length&&$("#voiceLength"))$("#voiceLength").disabled=false}b.disabled=false}
}
function assignVoice(c,row,words){
 const worker=voiceRun
 if(!worker||!words?.length)return
 const samples=worker.slice(words[0].start,words.at(-1).end)
 row.voice=-1
 if(!samples)return
 pendingRows.add(row)
 worker.encode(samples).then(v=>{
   pendingRows.delete(row)
   if(worker.closed||!db.chats.includes(c)||row.role!=='unknown'||row.pinned)return
   row.voice=worker.label(v,row);save()
   if(active===c)updateFeed()
 }).catch(()=>{pendingRows.delete(row);if(active===c&&follow)updateFeed();if(!worker.closed)notify('Модель голоса недоступна. Субтитры продолжаются.')})
}
let ownerEpoch=0
const bubbleRows=new WeakMap() // first reply → every reply under its name
function endVoices(cancel=false){
 const worker=voiceRun;voiceRun=null
 if(!worker)return
 worker.reset()
 if(cancel){worker.close();return}
 // The last replies are still being compared. Deleting the voice meanwhile wins.
 const epoch=ownerEpoch
 worker.tail.then(()=>{
   if(worker.remember&&worker.mine&&epoch===ownerEpoch){
     if(worker.said<3)notify('Твоих реплик пока мало, голос не запомнен. Отметь его в следующем разговоре.')
     else try{rememberOwner(worker.mine)}catch{notify('Голос не запомнен: на устройстве нет места.')}
   }
   worker.close()
 })
}

// Which rows continue the bubble above. Needed on the live screen only.
const joined=new WeakSet(),close=new WeakSet(),steady=new Steady()
let turnEnd=NaN,turnSize=0,draftJoins=false,draftOpen=false,settleTimer
function newTurn(){turnEnd=NaN;turnSize=0;draftJoins=draftOpen=false;steady.reset();clearTimeout(settleTimer)}
// Decide once, when the first words appear. The bubble never splits later.
function openDraft(start){
 if(!draft){draftOpen=false;return}
 if(!draftOpen){draftOpen=true;draftJoins=sameTurn(turnEnd,start,turnSize)}
}
function commit(c,lines,spans=[]){
 for(const [i,line] of lines.entries()){
   let cursor=0
   for(const text of sentencesOf(line)){
     const row={id:id(),text,role:'unknown'},n=text.split(/\s+/u).length
     const span=spans[i]?.slice(cursor,cursor+n),joins=draftOpen?draftJoins:sameTurn(turnEnd,span?.[0]?.start,turnSize)
     if(joins)joined.add(row)
     if(joins&&span?.[0]?.start-turnEnd<1)close.add(row)
     turnSize=(joins?turnSize:0)+text.length;draftOpen=false
     turnEnd=span?.at(-1)?.end??NaN
     c.rows.push(row)
     if(!actingDemo&&!c.movie)assignVoice(c,row,spans[i]?.slice(cursor,cursor+n))
     cursor+=n
   }
 }
 if(c.rows.length&&!actingDemo){if(!db.chats.includes(c))db.chats.unshift(c);save()}
}
function newChat(isMovie){return {id:id(),date:Date.now(),movie:isMovie,lang,rows:[]}}
let timing
function start(){
 if(capture||actingDemo)return
 nextLanguage=null
 if(!active){
   active=newChat(movie);timing=new WorkerTiming()
   if(!movie&&db.experiments.voice&&voiceReady){voiceRun=new VoiceEngine();voiceRun.known(owner())}
 }
 voiceRun?.reset()
 follow=true;state='loading';newTurn();render()
 // Time to the first word the person can read, including the wait for the
 // second result that confirms it.
 let firstWord=null
 const wasShown=(line=false)=>{
   if(firstWord==null||!draft&&!line)return
   if(page==='dialog'&&follow&&!db.timing&&!sheet.open&&!document.hidden)timing.displayed(firstWord,performance.now())
   firstWord=null
 }
 const run=new Capture(recogniser,result=>{
   if(capture!==run)return
   if(result.lines.length)commit(active,result.lines,result.spans)
   const next=result.lines.length||result.done?steady.reset(result.draft):steady.take(result.draft)
   clearTimeout(settleTimer)
   if(result.draft)settleTimer=setTimeout(()=>{if(capture===run&&draft!==steady.last){draft=steady.settle();openDraft(result.start);updateFeed();wasShown()}},600)
   if(result.first!=null)firstWord=result.first
   if(result.lines.length||draft!==next){
     draft=next;openDraft(result.start);updateFeed();wasShown(!!result.lines.length)
   }
 },()=>{state='live';if(page==='dialog')render();else status()},()=>{
   if(run.interrupted){pauseAfter=true;notify('Микрофон забрала система. Разговор на паузе.')}
   finished()
 },message=>{if(active?.rows.length)pauseAfter=true;finished();notify(message)},meter,timing)
 run.skipped=()=>{if(!run.told){run.told=true;notify('Телефон не успевает. Часть речи пропущена, разговор продолжается.')}}
 if(voiceRun)run.onBlock=block=>voiceRun?.append(block)
 capture=run
 run.start();stayAwake()
}
// The phone locks itself after 30 s without touches, and iOS then takes the
// microphone away. Keep the screen on only while listening.
let awake=null
async function stayAwake(){
 if(!capture||document.hidden||awake||!navigator.wakeLock)return
 try{
   const lock=await navigator.wakeLock.request('screen')
   if(!capture||awake){lock.release();return}
   awake=lock
   lock.addEventListener('release',()=>{if(awake===lock)awake=null;if(capture&&!document.hidden)stayAwake()})
 }catch{}
}
function letSleep(){const lock=awake;awake=null;lock?.release().catch(()=>{})}
let pauseAfter=false
function finished(){
 const c=active
 capture=null;letSleep();newTurn();draft='';follow=true
 if(pack&&page==='dialog'&&!actingDemo)preheat(recogniser)
 if(pauseAfter&&c){voiceRun?.reset();state='paused';pauseAfter=false}
 else{endVoices();active=null;state='idle'}
 render()
 if(!blocked&&!active&&c?.rows.length&&!actingDemo&&page==='dialog')notify(db.retention==='session'?'В истории до закрытия':'Сохранено в истории')
 if(nextLanguage&&!active){const code=nextLanguage;nextLanguage=null;queueMicrotask(()=>chooseLanguage(code).catch(e=>notify(e.message)))}
}
function stop(pause=false){
 if(!active||state==='ending')return
 clearTimeout(demoTimer)
 pauseAfter=pause
 if(capture){state='ending';if(page==='dialog')render();else status();capture.stop()}
 else{finished();actingDemo=false}
}
function demo(){
 if(active||!ui().demo.length)return
 active=newChat(movie);state='demo';actingDemo=true;follow=true;render()
 const samples=ui().demo
 if(!samples.length)return
 let i=0,n=0
 function tick(){
   if(!actingDemo)return
   const tokens=samples[i].split(' ')
   if(n<tokens.length){draft=tokens.slice(0,++n).join(' ');openDraft(null);demoTimer=setTimeout(tick,350)}
   else{commit(active,[samples[i]]);draft='';n=0;if(++i<samples.length)demoTimer=setTimeout(tick,750);else state='demo'}
   updateFeed()
 }
 tick()
}
let category=categories[0],replyQuery=''
function replyResults(){
 const result=replies(replyQuery,category)
 return result.map(({es,ru})=>'<div class="phrase"><p class="muted">'+h(ru)+'</p><p lang="'+h(lang)+'">'+h(es)+'</p><div class="row">'+btn('copyReply','Копировать','link','copy',es)+btn('saveReply',saved(normalize(es))?'В словаре':'В словарь','link','save',es)+'</div></div>').join('')||
 '<p class="muted">В разговорнике нет такой фразы. Попробуй одно слово или подготовь запрос к ИИ.</p>'
}
function replyBook(){
 replyQuery=''
 modal('Как сказать?', '<input type="search" id="replyInput" placeholder="Например, счёт или повтори" aria-label="Поиск по разговорнику">'+
 '<div class="categories">'+categories.map(c=>btn('category',c,c===category?'selected':'','',c)).join('')+'</div>'+
 '<div class="spread"><span class="help">'+(has('regions')?'Аргентина · ':'')+'без сети</span>'+(ai().ready?btn('askReply','Спросить ИИ','link','ai'):'')+'</div>'+
 '<div class="replyList" id="replies">'+replyResults()+'</div>')
}
// Snapshot the visible clause so ASR revisions cannot change a selection.
let selection=null
function selectFrom(el){
 const line=el.closest('.speech')
 if(!line)return null
 const tokens=[...line.querySelectorAll('button[data-a=lookup]')]
 const start=tokens.indexOf(el)
 if(start<0||tokens.length<2)return null
 return {words:tokens.map(b=>b.textContent),start,line:line.whole||line.dataset.whole||line.line||line.dataset.text}
}
function chooseEnd(){
 const {words,start}=selection
 modal('Несколько слов','<p class="muted">Коснись последнего слова выражения. Не больше шести слов подряд.</p><div lang="'+h(lang)+'" class="categories range">'+words.map((w,i)=>{
   const part=words.slice(Math.min(i,start),Math.max(i,start)+1)
   if(part.length>6||part.slice(0,-1).some(x=>/[.:,?!;]$/.test(x)))return '<span>'+h(w)+'</span>'
   return btn('endAt',w,i===start?'selected':'','',i)
 }).join('')+'</div>'+btn('endAt','Вернуться к слову','link','back',start))
}
function lookup(term,group=term,record=false,origin=null){
 selection=origin
 let word=saved(term)
 const pair=packs.wordPair(dict,lang,term)
 const meaning=word?.meaning||pair?.[1]||phrase(term)||''
 if(!storage.status.readOnly&&!changingPack&&record&&term&&meaning&&meaning.length<=600&&term.length<=120){
   if(!word){
     word={key:term,lang,lemma:pair?.[0]||term,level:0,meaning,due:0,favorite:false,scheduled:false}
     db.words.unshift(word)
   }
   word.hits=(word.hits||0)+1
   const idx=db.words.indexOf(word)
   if(idx>0){db.words.splice(idx,1);db.words.unshift(word)}
   word.queried=Date.now()
   save()
 }
 const full=origin?.line&&(knownPhrase(origin.line)||mt?.get(origin.line))
 const senses=meaning.split(/ · /).slice(0,3)
 const simple=!!meaning&&page!=='words'
 const film=page==='dialog'&&movie
 const scheduled=word&&word.scheduled!==false
 const filmActions=film&&simple&&word&&!storage.status.readOnly?
   '<p class="help">'+(blocked?'Изменения пока только в памяти.':scheduled?'Уже в словарике.':'Слово появится в карточках для повторения.')+'</p>'+
   btn('saveWord',scheduled?'Готово':'В словарик','primary',scheduled?'check':'plus',term)+
   (scheduled?'':btn('saveOnly','Не повторять','link','',term)):''
 const star='<button class="icon star" data-a="star" data-v="'+h(term)+'" aria-label="Избранное" aria-pressed="'+!!word?.favorite+'">'+(word?.favorite?'★':'☆')+'</button>'
 peek=page==='dialog'&&!!active
 modal(term,'<div class="spread"><div class="grow"><p class="muted">'+h(pair?.[0]&&pair[0]!==term?'Начальная форма · '+pair[0]:pairLabel())+'</p>'+(simple?'<p class="definition">'+h(senses[0])+'</p>'+(senses[1]?'<p class="muted">'+h(senses.slice(1).join(' · '))+'</p>':''):'')+(!meaning&&dictState!=='ready'?'<p class="help">'+h(dictMessage())+'</p>'+dictButton():'')+'</div>'+(word?star:'')+'</div>'+
  (full&&simple&&term.split(' ').length<origin.words.length?'<p class="whole"><small>Вся фраза</small>'+h(full)+'</p>':'')+filmActions+
  (group&&group!==term?item('expression',group,saved(group)?.meaning||dict[group]?.[1]||'Выражение','words',group):'')+
  (selection?btn('chooseEnd','Перевести несколько слов','link','words'):'')+
  (simple?'<details><summary>Изменить перевод или уровень</summary>':'')+
  (!meaning?'<p id="wordFallback" class="help">Ищу перевод на устройстве…</p>':'')+
  '<label>Значение<textarea id="meaning" rows="2" maxlength="600">'+h(meaning)+'</textarea></label>'+
  '<label>Уровень<select id="level">'+options(levels,levels[word?.level||0])+'</select></label>'+
  (word?.hits?'<p class="help">Запросов перевода · '+word.hits+'</p>':'')+
  (simple?'</details>':'')+
  (simple&&word&&!film&&!storage.status.readOnly?'<p class="help">'+(blocked?'Изменения пока только в памяти.':scheduled?'Уже в словарике.':'')+'</p>':'')+
  (filmActions?'':simple?btn('saveWord',scheduled?'Готово':'В словарик','primary',scheduled?'check':'plus',term):
    '<label class="row"><input type="checkbox" id="schedule" '+(!word||word.scheduled!==false?'checked':'')+'>Повторять по карточкам</label>'+btn('saveWord','Сохранить','primary','save',term))+
  (word&&!simple?btn('deleteWord','Удалить слово','danger','',term):''))
 if(!meaning){
   const field=$('#meaning'),note=$('#wordFallback')
   wordFallback(term).then(({translation,hint,packs,definition})=>{
     if(!note.isConnected||!sheet.open)return
     if(field.value){note.hidden=true;return}
     if(definition){field.value=definition;note.hidden=true;return}
     if(translation)field.value=translation
     note.innerHTML=translation?'Машинный перевод · проверь значение':h(hint)+(packs?btn('packs','Модели и словари','link'):'')
   })
 }
}
let position=0,matchIndex=0,historyScope='Все'
const pageSize=36
const chatName=c=>c.studyPhrase?'Учебная фраза':c.movie?'Кино':'Диалог'
const inScope=c=>historyScope==='Все'||(historyScope==='Кино'?c.movie:historyScope==='Мои фразы'?!c.movie&&c.rows.some(r=>r.role==='me'):!c.movie)
function matches(c){
 const needle=fold(query)
 if(!needle&&historyScope!=='Мои фразы')return []
 const found=[]
 c.rows.forEach((r,i)=>{
   if(historyScope==='Мои фразы'&&r.role!=='me')return
   if(!needle||fold(r.text).includes(needle)||(r.role==='me'&&fold(r.spoken||'').includes(needle)))found.push(i)
 })
 return found
}
function openHistory(c,latest=false){
 page='history';detail=c.id
 if(latest){query='';historyScope='Все'}
 const hits=matches(c)
 matchIndex=0
 position=Math.floor((hits[0]??(latest?Math.max(0,c.rows.length-1):0))/pageSize)*pageSize
 showPosition(hits[0]??(latest?c.rows.length-1:null))
}
function showPosition(hit){
 render()
 if(hit!=null)document.getElementById('row-'+hit)?.scrollIntoView({block:'center'})
 else window.scrollTo(0,0)
}
function historyPage(){
 const c=current()
 if(c){
   const hits=matches(c)
   const activeHit=hits[matchIndex]
   const rows=c.rows.slice(position,position+pageSize)
   const multiple=c.rows.length>pageSize
   const more=position+rows.length<c.rows.length
   const counts=multiple?'<div class="spread pager">'+(position?btn('prevRows','Раньше','link','back'):'<span></span>')+
     '<span class="help">'+(position+1)+'–'+(position+rows.length)+' из '+c.rows.length+'</span>'+(more?btn('nextRows','Позже','link','next'):'<span></span>')+'</div>':''
   const back=btn('historyBack','История','link','back')
   return back+title(chatName(c))+'<p class="muted">'+date(c.date)+' · '+lines(c.rows.length)+'</p><div class="toolbar">'+viewButton()+'</div>'+
     (hits.length?'<div class="spread matchBar"><span>Найдено · '+(matchIndex+1)+' из '+hits.length+'</span><div class="row">'+btn('prevMatch','Предыдущее совпадение','icon','back')+btn('nextMatch','Следующее совпадение','icon','next')+'</div></div>':'')+
     counts+'<div class="stack">'+(guessed(c).length?item('myRows','Проверить мои реплики · '+guessed(c).length,'Подтверди свои слова и посмотри ошибки','check'):'')+rows.map((r,j)=>{
       const mine=r.role==='me'
       const changed=mine&&r.spoken&&r.spoken!==r.text
       const own=changed?'<details><summary>Показать исходную расшифровку</summary><p class="muted">'+h(r.text)+'</p></details>':''
       return '<article id="row-'+(position+j)+'" class="card stack tight historyRow '+(position+j===activeHit?'highlight':'')+'">'+(r.voice!=null&&r.role==='unknown'?'<p class="help">'+voiceName(r.voice)+'</p>':'')+(r.provisional?'<p class=help>Черновик · распознавание прервано</p>':'')+speech(changed?r.spoken:r.text,sentenceAt(c.rows,position+j))+own+
         (!c.movie&&c!==active?btn('editRow',mine?has('grammar')&&!db.lessons.some(l=>l.row===r.id)&&suggestion(r.spoken||r.text)?'Я · Возможная ошибка':'Я · Разобрать':r.role==='other'?'Собеседник':'Кто сказал?','link','pen',r.id):'')+'</article>'
     }).join('')+counts+
     (c!==active?btn('shareAI','Разобрать с ИИ','primary','ai')+btn('removeChat','Удалить запись','danger'):'')+'</div>'
 }
 return title('История')+
 '<div class="segs scope">'+['Все','Диалог','Кино','Мои фразы'].map(v=>btn('scope',v,v===historyScope?'active':'','',v)).join('')+'</div>'+
 '<input type="search" id="query" placeholder="Найти фразу" aria-label="Найти фразу" value="'+h(query)+'"><div class="stack gap" id="historyList">'+historyList()+'</div>'
}
function historyList(){
 return myChats().filter(inScope).map(c=>{
   const hits=matches(c)
   if(!hits.length&&(fold(query)||historyScope==='Мои фразы'))return ''
   const found=c.rows[hits[0]||0]
   const text=found?.role==='me'&&found.spoken?found.spoken:found?.text
   return text?item('openHistory',text,date(c.date)+' · '+chatName(c)+(hits.length?' · найдено '+hits.length:' · '+lines(c.rows.length)),c.movie?'film':'dialog',c.id):''
 }).join('')||'<div class="card muted">'+(query||historyScope!=='Все'?'Совпадений нет.':'Здесь появятся подтверждённые фразы. Аудио не сохраняется.')+'</div>'+(db.chats.length>myChats().length?'<p class="help">Показаны записи · '+h(langInfo().name)+'. Другие языки видны после смены языка.</p>':'')
}
// Replies the voice model took for the owner's. Nothing is graded before the
// person confirms them.
const guessed=c=>c===active||c.movie?[]:c.rows.filter(r=>r.voice===0&&r.role==='unknown')
function myRows(){
 modal('Мои реплики','<p class="muted">Сними отметку там, где говорил не ты. Подтверждённые реплики попадут в «Мои фразы».</p><div class="card stack" id="mine">'+
 guessed(current()).map(r=>'<label class="row"><input type="checkbox" checked value="'+h(r.id)+'"><span lang="'+h(lang)+'">'+h(r.text)+'</span></label>').join('')+'</div>'+
 btn('confirmMine',has('grammar')?'Подтвердить и проверить':'Подтвердить','primary','check'))
}
function confirmMine(){
 const c=current(),shown=[...panel.querySelectorAll('#mine input')],mine=new Set(shown.filter(x=>x.checked).map(x=>x.value)),found=[]
 // A late result that was not on the list waits for the next time.
 for(const r of guessed(c).filter(r=>shown.some(x=>x.value===r.id))){
   const yes=mine.has(r.id)
   mark(db,c,c.rows.indexOf(r),yes?'me':'unknown',yes?r.text:'')
   const fix=yes&&has('grammar')&&suggestion(r.text)
   if(fix)found.push(item('myFix',fix.correction,r.text+' · '+fix.topic,'study',r.id))
 }
 if(mine.size<shown.length)ownerEpoch++
 save();render()
 modal(found.length?'Возможные ошибки · '+found.length:'Готово',(found.length?'<p class="muted">Открой правку, прочитай объяснение и добавь её в практику.</p><div>'+found.join('')+'</div>':
  '<p>'+(mine.size?'Реплики подтверждены · '+mine.size+'.':'Подписи сняты.')+(mine.size&&has('grammar')?' Встроенные правила явных ошибок не нашли. Они знают только частые ошибки, подробнее разберёт ИИ.':'')+'</p>')+
  (mine.size?btn('shareAI','Разобрать с ИИ',found.length?'secondary':'primary','ai'):btn('close','Закрыть','primary')))
}
function editRow(){
 const r=row();role=r.role
 // A phrase typed by hand is always the learner's own.
 const own=!!current().studyPhrase,lesson=db.lessons.some(l=>l.row===r.id)
 modal(own?'Моя фраза':'Кто это сказал?','<p class="muted">'+h(r.text)+'</p><div class="segs" id="roles" '+(own?'hidden':'')+'>'+[['me','Я'],['other','Собеседник'],['unknown','Не знаю']].map(([k,v])=>btn('role',v,k===role?'active':'','',k)).join('')+'</div>'+
 '<div class="stack" id="own"><label>'+(own?'Фраза':'Как это прозвучало')+'<textarea id="spoken" lang="'+h(lang)+'" rows="3" maxlength="500">'+h(r.spoken||r.text)+'</textarea></label><p class="help">'+(own?'':'Исправь то, что записано неверно. ')+'Свои ошибки оставь, их и разберём.</p>'+(has('grammar')?btn('suggest','Проверить грамматику','primary','check'):'')+(ai().ready?btn('analyse','Разобрать с ИИ','secondary','ai'):'')+btn('custom','Исправить самому',has('grammar')?'secondary':'primary','pen')+'</div>'+btn('mark','Сохранить','link')+(lesson?'<p class="help">Если изменить автора или текст, задание по этой реплике удалится.</p>':''))
 showRole()
}
function showRole(){
 $('#own').hidden=role!=='me'
 for(const b of $('#roles').children)b.classList.toggle('active',b.dataset.v===role)
 const b=$('[data-a=mark]');b.textContent=role==='me'?'Сохранить без проверки':'Сохранить';b.className=role==='me'?'link':'primary'
}
function propose(lesson){
 lessonSelected=lesson
 modal('Возможная правка','<p>'+h(lesson.source)+'</p><h2 class="good">'+h(lesson.correction)+'</h2><p>'+h(lesson.note)+'</p><p class="help">Проверь, тот ли это смысл. В разных странах говорят по-разному.</p>'+btn('addLesson','Добавить в практику','primary','study')+btn('editRow','Назад','link','back',selected))
}
let subset='Мой словарик',order='Недавние',wordLimit=50
const subsets=['Мой словарик','Просмотренные','Все слова','Выражения','Ещё учу','Уже знаю']
const ordering=['Недавние','Частые','По алфавиту']
function wordsPage(){
 return title('Словарь',btn('newWord','Новое слово','icon','plus'))+
 '<div class="row"><input type="search" id="wordFilter" value="'+h(wordFilter)+'" placeholder="'+h(langInfo().name)+' или русский" aria-label="Поиск"><button class="icon star" data-a="favorites" aria-pressed="'+favorites+'" aria-label="Избранное">'+(favorites?'★':'☆')+'</button></div>'+
 '<div class="row gap pills"><select aria-label="Какие слова" id="subset">'+options(subsets,subset)+'</select><select aria-label="Сортировка" id="order">'+options(ordering,order)+'</select></div>'+
 '<div id="wordsList" class="stack tight gap">'+wordsList()+'</div><div class="spread wrap gap">'+btn('import','Добавить из файла','link')+btn('export','Сохранить список в файл','link')+'</div>'
}
function matchingWords(){return wordResults(myWords(),wordFilter,favorites,subset,order,lang)}
function wordsList(){
 const list=matchingWords()
 if(!list.length)return '<p class="card muted">'+(!myWords().length?'Коснись слова в субтитрах и нажми «В словарик». Или добавь его через «+».':subset==='Мой словарик'&&!wordFilter?'В словарике пока пусто. Слова, перевод которых ты смотрел, лежат в «Просмотренные».':'Совпадений нет. Проверь фильтры.')+'</p>'
 return '<p class="help">'+plural(list.length,'слово','слова','слов')+'</p>'+list.slice(0,wordLimit).map(w=>'<button class="item" data-a="lookup" data-v="'+h(w.key)+'"><span class="grow"><strong>'+h(w.key)+'</strong><small>'+h(w.meaning)+'</small></span>'+
   (w.favorite?'<b class="fav" aria-label="Избранное">★</b>':'')+(w.scheduled===false?'':'<span class="tag">учу</span>')+icon('next')+'</button>').join('')+
 (list.length>wordLimit?btn('moreWords','Ещё слова','secondary'):'')
}
function cardOptions(){
 modal('Карточки слов','<label>Что показывать сначала<select id="reverse">'+options([langInfo().name,'Русский'],db.reverse?'Русский':langInfo().name)+'</select></label>'+
 '<label class="row"><input type="checkbox" id="written" '+(db.written?'checked':'')+'>Вводить ответ</label>'+
 '<p class="help">После проверки оцени, как легко вспомнилось слово. Грамматические задания всегда на изучаемом языке.</p>'+btn('cardApply','Готово','primary'))
}
function studyPage(){
 if(task)return exercise()
 const today=daily({words:myWords(),lessons:myLessons()})
 const tabs=['Сегодня','Правила','Прогресс']
 let s=title('Практика')+'<div class="segs">'+tabs.map(t=>btn('tab',t,tab===t?'active':'','',t)).join('')+'</div><div class="stack gap">'
 if(tab==='Сегодня'){
   const deck=[...myLessons(),...myWords().filter(w=>w.scheduled!==false)]
   const next=deck.filter(x=>x.due>Date.now()).sort((a,b)=>a.due-b.due)[0]
   const batch=today.slice(0,5),grammar=batch.filter(x=>x.questions).length
   s+='<section class="card stack daily"><div class="label">К повторению</div>'+
    (today.length?'<div class="spread"><strong class="count">'+today.length+'</strong><p class="muted">В этом занятии<br>Грамматика · '+grammar+'　Слова · '+(batch.length-grammar)+'</p></div>'+btn('practice','Начать занятие · '+batch.length,'primary','play'):
     '<h2>'+(next?'На сегодня всё':'С чего начать?')+'</h2><p class="muted">'+(next?'Следующее повторение · '+date(next.due):'Введи свою фразу или выбери реплику после разговора. Тогда здесь появится личное задание.')+'</p>'+
     (next?btn('free','Потренироваться ещё','secondary','play'):btn('manual','Разобрать свою фразу','primary','pen')))+'</section>'
   if(myWords().length)s+=btn('cardOptions','Карточки · '+(db.reverse?'русский → '+langLower():langLower()+' → русский')+(db.written?' · с вводом':''),'link','gear')
   if(myLessons().length){
     const focus=myLessons().find(l=>l.due&&l.streak===0)||myLessons()[0]
     s+='<div class="spread"><h2>Моя грамматика</h2>'+btn('tab','Все правила','link','next','Правила')+'</div>'+
        item('lesson',focus.topic,focus.source,'study',focus.id)
   }
   if(deck.length)s+=item('manual','Разобрать свою фразу','Проверить грамматику и добавить задание','pen')
   if(ai().ready)s+=item('ai','Разговор с ИИ','Практика с твоей моделью · '+langInfo().name,'ai')
   const recent=myWords().filter(w=>w.scheduled===false&&w.level<3).slice(0,4)
   if(recent.length)s+='<h2>Из словаря</h2>'+recent.map(w=>item('enroll',w.key,'В повторение · '+w.meaning,'plus',w.key)).join('')
 }else if(tab==='Правила'){
   const groups=new Map()
   for(const l of myLessons()){
     if(!groups.has(l.topic))groups.set(l.topic,[])
     groups.get(l.topic).push(l)
   }
   s+=[...groups].sort((a,b)=>b[1].length-a[1].length).map(([topic,lessons])=>
     '<div class="spread"><h2>'+h(topic)+'</h2><span class="badge">'+lessons.length+'</span></div>'+
     lessons.map(l=>'<article class="card stack tight"><p class="muted">'+h(l.source)+'</p><h2 class="good">'+h(l.correction)+'</h2><p>'+h(l.note)+'</p>'+
      '<p class="help">'+(l.due>Date.now()?'Повторить '+date(l.due):'Пора повторить')+'</p><div class="spread">'+btn('lesson','Повторить','link','study',l.id)+
      (ai().ready?btn('coach','С ИИ','link','ai',l.id):'')+btn('removeLesson','Убрать','link','',l.id)+'</div></article>').join('')
   ).join('')||'<p class="card muted">Здесь соберутся подтверждённые исправления твоих реплик.</p>'
 }else{
   const items=[...myWords(),...myLessons()]
   s+='<div class="stats">'+[[myWords().length,'Слов'],[myLessons().length,'Заданий'],[items.reduce((a,v)=>a+(v.attempts||0),0),'Повторов']].map(([n,t])=>'<div><b>'+n+'</b><small>'+t+'</small></div>').join('')+'</div>'
   const tricky=myLessons().filter(l=>l.attempts&&l.streak===0)
   if(tricky.length)s+=item('tricky','Повторить сложные · '+tricky.length,'Ошибки последнего подхода. Расписание сохранится.','study')
   s+='<h2>Уровни слов</h2><div class="card levels">'+levels.map((v,i)=>{const n=myWords().filter(w=>w.level===i).length;return '<div class="spread"><span>'+h(v)+'</span><i class="bar2"><i style="width:'+Math.round(100*n/Math.max(1,myWords().length))+'%"></i></i><b>'+n+'</b></div>'}).join('')+'</div>'
 }
 return s+'</div>'
}
function begin(items,free=false){
 if(!items.length)return
 task={queue:items.slice(0,5),i:0,q:0,ok:true,shown:false,difficult:[],free}
 render();window.scrollTo(0,0)
}
function exercise(){
 const t=task, item=t.queue[t.i]
 if(!item)return title('Занятие завершено')+'<div class="card stack"><h2>Повторено · '+t.i+'</h2><p>Уверенно · '+(t.i-t.difficult.length)+'　Сложно · '+t.difficult.length+'</p>'+
 (t.difficult.length?btn('retry','Закрепить сложные','secondary','play')+'<p class="help">Дополнительная тренировка не изменит сроки повторения.</p>':'')+
 btn('endPractice','К практике','primary')+'</div>'
 const q=item.questions?.[t.q]
 const typing=!!q||db.written
 const spanish=!!q||db.reverse
 const answer='<input id="answer" lang="'+(spanish?h(lang):'ru')+'" autocapitalize="off" autocomplete="off" autocorrect="off" spellcheck="false" maxlength="800" placeholder="'+(!q?'Твой перевод':q[0].includes('___')?'Пропущенное слово':'Исправленная фраза')+'" aria-label="Ответ">'+
 (spanish&&ui().accents?'<div class="accents">'+Array.from(ui().accents).map(c=>btn('accent',c,'',null,c)).join('')+'</div>':'')
 return '<div class="spread"><span class="label">'+(t.i+1)+' из '+t.queue.length+(t.free?' · Тренировка':'')+'</span>'+btn('endPractice','Завершить','link')+'</div>'+
 '<progress value="'+(t.i+(t.q+(t.shown?1:0))/(item.questions?.length||1))+'" max="'+t.queue.length+'" aria-label="Прогресс занятия"></progress>'+
 '<section class="card stack gap"><div class="label">'+h(item.topic||'Вспомни перевод')+'</div><p class="big" lang="'+(q||!db.reverse?h(lang):'ru')+'">'+h(q?q[0]:db.reverse?item.meaning:item.key)+'</p>'+
  (!t.shown?(typing?answer:'')+btn('check',typing?'Проверить':'Показать ответ','primary')+(typing?btn('reveal','Не помню','link'):''):
  (q?'<p>'+h(t.answer?answerFeedback(t.answer,q[1]):'Правильный ответ')+'</p>'+(!t.correct&&t.answer?'<p class="muted">'+h(t.answer)+'</p>':'')+
  '<h2 class="good" lang="'+h(lang)+'">'+h(t.q===0?item.correction:q[0].replace('___',()=>q[1]))+'</h2><p>'+h(item.note)+'</p>'+btn('next',item.questions[t.q+1]?'Новый пример':'Дальше','primary'):
  (db.written?'<p>'+h(recallFeedback(t.answer,item,db.reverse))+'</p><p class="muted">'+h(t.answer)+'</p>':'')+'<h2>'+h(db.reverse?item.key:item.meaning)+'</h2><div class="grades">'+btn('again','Ещё раз','secondary')+btn('difficult','Трудно','secondary')+btn('remember','Помню','primary')+btn('easy','Легко','secondary')+'</div>'))+'</section>'
}
function advance(ok,grade){
 const t=task, item=t.queue[t.i]
 if(item.questions?.[t.q+1])t.q++
 else{
   if(!ok||grade==='difficult')t.difficult.push(item)
   if(!t.free){
     if(db.words.includes(item))gradeWord(item,grade)
     else if(db.lessons.includes(item))review(item,ok)
     save()
   }
   t.i++;t.q=0;t.ok=true
 }
 t.shown=false;t.answer='';render();window.scrollTo(0,0)
}
// A spoken reply lives only in the unsent composer. It never enters the
// conversation archive or a network request when the microphone stops.
let dictation=null
function dictate(){
 if(!pack)throw Error('Сначала загрузи пакет речи.')
 if(active||capture)throw Error('Сначала заверши диалог.')
 if(request||dictation)return
 if(aiDraft.length>=1950)throw Error('В поле ответа уже слишком много текста.')
 const original=aiDraft.trim()
 let confirmed='',partial='',timer
 function show(){
   const el=$('#voiceText')
   if(!el)return
   el.textContent=[confirmed,partial].filter(Boolean).join(' ')||'Жду речь · '+langInfo().name+'…'
 }
 function finish(message){
   clearTimeout(timer)
   if(dictation!==run)return
   dictation=null
   const text=[confirmed,partial].filter(Boolean).join(' ')
   const combined=[original,text].filter(Boolean).join(' ')
   if(combined.length<=2000)aiDraft=combined
   sheet.close()
   render()
   $('#question')?.scrollIntoView({block:'center'})
   notify(message||(combined.length>2000?'Ответ слишком длинный. Попробуй короче.':text?'Проверь текст перед отправкой.':'Не расслышал фразу. Попробуй ещё раз.'))
 }
 modal('Ответ голосом','<p class="micState" id="voiceStatus">Готовлю микрофон…</p><p id="voiceText" class="big" lang="'+h(lang)+'"></p>'+
  '<p class="help">До 30 секунд · '+h(langInfo().name)+'. Распознавание на устройстве. После остановки проверь текст. В ИИ ничего не уйдёт без нажатия «Отправить».</p>'+
  btn('stopVoice','Остановить и вставить','primary','stop')+btn('close','Отмена','link'))
 const run=dictation=new Capture(recogniser,data=>{
   if(dictation!==run)return
   if(data.lines.length)confirmed=[confirmed,...data.lines].filter(Boolean).join(' ')
   partial=data.draft
   show()
 },()=>{
   if(dictation!==run||!sheet.open)return
   const status=$('#voiceStatus')
   status.classList.add('live')
   status.innerHTML='<span class="meter"><i></i><i></i><i></i></span> Микрофон включён'
   show()
   timer=setTimeout(()=>{if(dictation===run)stopVoice()},30000)
 },()=>finish(),finish,level=>{const el=$('#voiceStatus .meter');if(el)el.style.setProperty('--volume',Math.min(1,level*12).toFixed(2))})
 run.start()
}
function stopVoice(){
 if(!dictation)return
 const status=$('#voiceStatus')
 if(status)status.textContent='Уточняю текст…'
 dictation.stop()
}
function discardVoice(){
 if(!dictation)return
 dictation.close()
 dictation=null
}
function aiPage(){
 const history=chat.map((m,i)=>'<div class="bubble '+(m.role==='user'?'me':'')+'">'+h(m.content)+(m.role==='user'&&!request?'<br>'+btn('fromChat','Разобрать фразу','link','pen',i):'')+'</div>').join('')
 return title('Занятие с ИИ',btn('configure','ИИ-помощник','icon','gear'))+
 '<div class="stack"><div class="spread"><span class="muted grow">'+h(ai().label)+' · '+h(langInfo().name)+'</span>'+btn('clearAi','Очистить','link')+'</div>'+
 (history||'<section class="card stack"><span class="label">Разговорная практика</span><h2 lang="'+h(lang)+'">'+h(ui().topic||langInfo().name)+'</h2><p class="muted">Выбери тему или напиши свой вопрос. Преподаватель может объяснять ошибки по-русски.</p>'+ui().topics.map(x=>btn('topic',x,'secondary','',x)).join('')+'</section>')+
 '<textarea id="question" '+(request?'disabled':'')+' maxlength="2000" rows="3" placeholder="Напиши на изучаемом языке или по-русски">'+h(aiDraft)+'</textarea>'+
 (!request&&!active?'<div class="spread voiceActions">'+(pack?btn('dictate','Сказать голосом','link','mic'):noModel?'':btn('prepare','Загрузить речь','link','down'))+btn('reviewDraft','Разобрать','link','pen')+'</div>':'')+
 '<p class="help">Получатель · '+h(ai().recipient)+'. Модель получит текст, до 10 предыдущих сообщений занятия и инструкцию преподавателя. Аудио и история разговоров остаются здесь. Чат хранится до перезагрузки.</p>'+
 (request?btn('cancel','Отменить запрос','secondary'):btn('send','Отправить','primary','send'))+'</div>'
}
let aiPreset='ollama'
function configure(){
 const c=db.ai||{}
 aiPreset=c.preset||aiPreset
 const preset=presets[aiPreset]
 modal('ИИ-помощник','<p class="muted">Объясняет ошибки и беседует на изучаемом языке. Без твоего нажатия ничего не отправляется.</p>'+
 item('navHistory','Без настройки','Открой разговор в истории и нажми «Разобрать с ИИ». Подойдёт ChatGPT, Claude или другое приложение','history')+
 '<details id="ownServer" '+(db.ai?'open':'')+'><summary>Своя модель или сервер</summary><div class="stack">'+
 '<div class="segs" id="presets">'+Object.entries(presets).map(([k,v])=>btn('aiPreset',v.title,k===aiPreset?'active':'','',k)).join('')+'</div>'+
 '<p class="help" id="presetHint">'+h(preset.hint)+'</p>'+
 input('url','Адрес сервера',c.preset===aiPreset&&c.url?c.url:preset.url,'url')+input('model','Название модели',c.model||'')+
 input('secret','Ключ доступа, если нужен','','password')+
 '<p class="help">Ключ не сохраняется и стирается при перезагрузке. Перед первой отправкой покажем, кто и что получит. Адрес без HTTPS подходит только для localhost.</p>'+
 btn('connect',ai().ready?'Сохранить':'Включить ИИ-помощник','primary')+(db.ai?btn('disconnect','Выключить ИИ-помощник','danger'):'')+'</div></details>')
 $('#url').placeholder='https://example.org/v1/chat/completions'
}
function settings(){
 const first=timing?.starts.length?'<h3>До первого текста</h3><p>Медиана · '+timing.firstText(.5)+' мс'+(timing.starts.length>=20?'<br>95-й процентиль · '+timing.firstText(.95)+' мс':'')+'</p><p class="help">Замеров · '+timing.starts.length+'. Оценка от начала первого слова по разметке модели до обновления субтитров. Учитываем до 100 последних фрагментов с черновиком.</p>':''
 const stats=timing?.count?'<details><summary>Скорость обработки</summary>'+first+'<h3>Ответ движка</h3><p>Медиана · '+timing.percentile(.5)+' мс<br>95-й процентиль · '+timing.percentile(.95)+' мс</p><p class="help">Время от отправки 40 мс звука до ответа движка, включая очередь. Это не задержка появления фразы. Только текущий или последний сеанс, без записи на диск.</p></details>':''
 const version=build?.version?'Habla '+build.version+' ('+build.build+')':'Habla · сборка разработчика'
 const missing=!active&&!noModel&&missingFor(lang).length
 modal('Настройки',
 '<h3>Вид</h3><div class="segs" role="group" aria-label="Тема">'+themes.map(([k,v])=>'<button data-a="theme" data-v="'+k+'" class="'+(k===db.theme?'active':'')+'" aria-pressed="'+(k===db.theme)+'">'+v+'</button>').join('')+'</div>'+
 (movie&&page==='dialog'?'<p class="help">«Кино» всегда тёмное, чтобы не светить в комнате.</p>':'')+
 item('font','Вид субтитров',modeName()+' · размер '+db.font,'type')+
 '<h3>Язык</h3><button class="item" id="settingsLanguage" data-a="languages">'+badge(lang)+'<span class="grow"><strong>'+h(langInfo().name)+'</strong><small>'+h(languageStatus(lang))+'</small></span>'+icon('next')+'</button>'+
 (missing?speechButton('secondary'):'')+
 (!active&&partialPack.length&&!pack?btn('cancelPartial','Удалить файлы незавершённой загрузки','link'):'')+
 item('packs','Модели и словари',modelSummary(),'down')+
 (active?'':'<h3>Диалог</h3>'+item('voicePanel','Кто говорит',db.experiments.voice&&voiceReady?'Включено · пробная функция':'Отличать меня от собеседника','mic'))+
 '<h3>Мои данные</h3>'+
 '<label class="item pick">'+icon('history')+'<span class="grow"><strong>История</strong></span><select id="retention" aria-label="Хранить разговоры">'+retentionOptions.map(([k,v])=>'<option value="'+k+'" '+(db.retention===k?'selected':'')+'>'+v+'</option>').join('')+'</select></label>'+
 item('transfer','Перенос данных','Слова и задания на другое устройство','send')+
 '<p class="help">Хранится только текст. Слова и задания не удаляются по сроку.</p>'+
 '<h3>Дополнительно</h3>'+
 item('configure','ИИ-помощник',ai().ready?ai().label:'Разбор ошибок и беседа','ai')+
 '<details id="about"><summary>О приложении</summary><p class="muted">'+h(version)+'<br>'+(offline?'Открывается без сети.':h(offlineError||'Готовлю работу без сети…'))+'</p>'+
 '<p id="updateStatus" class="help" role="status">'+h(updateText)+'</p><div id="updateActions">'+updateActions()+'</div>'+
 '<p class="help">Звук обрабатывается на устройстве и не сохраняется. Слова и разговоры хранит браузер'+(storage.status.backend==='indexeddb'?'':' (localStorage)')+', с Mac они не синхронизируются. Если на устройстве мало места, браузер может их стереть, поэтому важное сохраняй в файл.</p>'+stats+
 '<div class="row wrap"><a href="Credits.txt" target="_blank" rel="noopener">Источники и лицензии</a><a href="TinyASR-GPL.txt">GPL</a><a href="Silero-MIT.txt">MIT</a><a href="source/README.txt" target="_blank" rel="noopener">Исходный код</a></div></details>'+
 (!active?btn('wipe','Стереть все мои данные','danger'):''))
}
function packsPanel(){
 const models=(catalog?.models||[]).filter(m=>m.engine==='tinyasr')
 const names=codes=>codes.map(c=>langInfo(c).name).join(', ')
 const vad=packs.vadSpec(catalog),engine=packs.engineSpec(build)
 const base=[engine,vad].filter(Boolean).reduce((a,x)=>a+(x.bytes||0),0)
 const row=(title,desc,actions)=>'<div class="item pack"><span class="grow"><strong>'+h(title)+'</strong><small>'+h(desc)+'</small></span>'+(actions?'<div class="packActions">'+actions+'</div>':'')+'</div>'
 // The size is enough on the button, the full name is for the screen reader.
 const load=(verb,bytes,value)=>'<button class="pill" data-a="packGet" data-v="'+h(value)+'" aria-label="'+verb+' · '+bytes+'">'+icon('down')+(verb==='Обновить'?verb+' · ':'')+bytes+'</button>'
 // A choice appears only when the language has more than one model.
 const own=packs.modelsFor(lang,catalog,db.packs)
 const usedKey=recogniser?modelKey(recogniser.model):''
 const option=m=>{
   const key=modelKey(m),ready=packState.get((m.cache===packs.USER_MODELS?'u:':'m:')+m.item.id)
   return '<label class="item choice"><input type="radio" name="speechModel" value="'+h(key)+'" '+(key===usedKey?'checked':'')+' '+(active||!ready?'disabled':'')+'><span class="grow"><strong>'+h(m.name)+'</strong><small>'+h((m.cache===packs.USER_MODELS?'Своя модель · ':'')+packs.size(m.bytes)+(ready?' · на этом устройстве, без сети':' · не скачана'))+'</small></span></label>'
 }
 const total=m=>packs.size(m.bytes+(packState.get('base')?0:base))
 let out='<h3>Распознаёт речь</h3>'+
  (own.length>1?'<p class="help">'+h(langInfo().name)+' · выбери модель</p><div class="choices">'+own.map(option).join('')+'</div>':'')
 for(const m of models){
   const there=packState.get('m:'+m.id)
   out+=row('TinyASR','Понимает '+names(m.languages).toLowerCase()+(there?' · '+packs.size(m.bytes)+' на устройстве':''),
     there?btn('packRemove','Удалить','link','', 'm:'+m.id):load('Скачать',total(m),'m:'+m.id))
 }
 if(!models.length)out+='<p class="help">Список моделей недоступен. Открой Habla с подключением к сети.</p>'
 for(const m of db.packs.models)out+=row(m.name,'Своя модель · '+names(m.languages).toLowerCase()+' · '+packs.size(m.bytes),btn('userRemove','Удалить','link','','m:'+m.id))
 out+='<h3>Переводит слова</h3>'
 for(const d of catalog?.dictionaries||[]){
   const sp=packs.dictionaryFor(d.from,catalog)
   const builtIn=packs.bundled(sp,build)
   const there=builtIn||packState.get('d:'+d.id)
   const previous=!there&&packState.get('previous:'+d.id)
   out+=row(langInfo(d.from).name+' → русский',(d.entries?plural(d.entries,'запись','записи','записей').replace(/^\d+/,n=>Number(n).toLocaleString('ru')):'')+(builtIn?' · уже в приложении':there?' · '+packs.size(d.bytes)+' на устройстве':previous?' · пока работает прежний словарь':''),
     (builtIn||there?'':load(previous?'Обновить':'Скачать',packs.size(d.bytes),'d:'+d.id))+
     (!builtIn&&(there||previous)?btn('packRemove','Удалить','link','','d:'+d.id):''))
 }
 for(const d of db.packs.dictionaries)out+=row(d.name,'Свой словарь · '+d.from.toUpperCase()+' → '+d.to.toUpperCase()+' · '+d.entries.toLocaleString('ru')+' · '+packs.size(d.bytes)+(d.license?' · '+d.license:''),btn('userRemove','Удалить','link','','d:'+d.id))
 const t=packs.translatorFor(lang,catalog)
 out+='<h3>Переводит фразы</h3>'+(t?row(langInfo().name+' → русский',mtReady?packs.size(bytesOf(t.list))+' · на устройстве':'Слова и предложения без сети.'+(t.files.route.length>1?' Перевод через английский.':'')+' Нужно около 500 МБ свободной памяти.',
   mtReady?btn('packRemove','Удалить','link','','t:'+lang):load('Скачать',packs.size(bytesOf(t.list.filter(s=>!mtHave.has(s.url)))),'t:'+lang)):'<p class="help">Для языка «'+h(langInfo().name)+'» пока нет.</p>')
 const local=packs.dialectsFor(lang,catalog)
 if(local.length)out+='<h3>Диалекты</h3>'+item('languages',local.find(s=>s.item.id===db.dialects[lang])?.item.name||'Не выбран',local.map(s=>s.item.name).join(', '),'words')
 out+='<h3>Объясняет ошибки</h3>'+item('configure','ИИ-помощник',ai().ready?ai().label:'Выключен · Ollama, LM Studio или свой сервер','ai')+
  '<p role="status" class="help" id="packProgress"></p>'+
  '<details><summary>Добавить свою модель или словарь</summary><div class="stack tight"><label class="upload secondary">Модель речи .tzf<input type="file" id="modelFile" accept=".tzf" hidden></label>'+
  '<label class="upload secondary">Словарь .json<input type="file" id="dictFile" accept=".json,application/json" hidden></label>'+
  '<p class="help">Модель в формате TinyASR, языки определятся сами. Словарь до 30 МБ: {"habla_dictionary": 1, "from", "to": "ru", "name", "license", "entries"}.</p></div></details>'
 modal('Модели и словари',out)
}
const retentionOptions=[['session','До закрытия'],['7','7 дней'],['30','30 дней'],['forever','Бессрочно']]
// Remove expired conversations. Words stay; phrases with lessons stay.
function expire(){
 const days=Number(db.retention)
 if(storage.status.readOnly||db.retention==='forever')return 0
 const cutoff=db.retention==='session'?Infinity:Date.now()-days*86400000
 const old=db.chats.filter(c=>c!==active&&c.date<cutoff)
 for(const c of old)removeChat(db,c)
 if(old.length)save()
 return old.length
}

function askToAnalyse(){
 const r=row()
 if(!r||current()?.movie||role!=='me'||!field('spoken'))throw Error('Подтверди свою фразу')
 aiSource={row:r.id,chat:current().id,text:field('spoken')}
 if(!ai().ready){configure();return}
 confirmAnalysis()
}
// Any assistant the person already uses, with any plan: the text goes through
// the system share sheet or the clipboard, so there is no key and no server.
const apps=[['ChatGPT','https://chatgpt.com/'],['Claude','https://claude.ai/new'],['Gemini','https://gemini.google.com/app']]
let shareMine=false
function lessonText(c,mine){
 const said=c.rows.filter(r=>!mine||r.role==='me').map(r=>(c.movie||mine?'':r.role==='me'?'Я: ':r.role==='other'?'Собеседник: ':r.voice===0?'Я (предположительно): ':r.voice>0?'Собеседник (предположительно): ':'')+(r.role==='me'&&r.spoken||r.text))
 let from=said.length,size=0
 while(from>0&&size+said[from-1].length<12000)size+=said[--from].length+1
 const task=c.movie?'Это субтитры видео. Выбери 7 полезных выражений, объясни их по-русски и придумай по примеру.':
  mine?'Это мои реплики. Исправь ошибки: моя фраза, правильный вариант, короткое объяснение по-русски. Отдели ошибки от стиля и региональной нормы.':
  'Это расшифровка живого разговора. Подписи «Я» и «Собеседник» есть не везде. Не приписывай мне чужие реплики: если автор неясен, спроси. Исправь ошибки в моих репликах и объясни по-русски. Потом выбери 5 полезных выражений собеседника.'
 return 'Я учу '+langLower()+' язык, родной русский. '+task+' В конце дай 5 коротких упражнений и проверяй мои ответы по одному. Текст распознан автоматически, возможны неточности.\n\n'+said.slice(from).join('\n')
}
function sharePanel(){
 const c=current();if(!c)return
 const own=!c.movie&&c.rows.some(r=>r.role==='me');if(!own)shareMine=false
 const phone=!!navigator.share
 modal('Разобрать с ИИ','<p class="muted">Подойдёт приложение, которым ты уже пользуешься. Ключи и настройка не нужны.</p>'+
 (own?'<div class="segs">'+btn('shareScope','Весь разговор',shareMine?'':'active')+btn('shareScope','Только мои фразы',shareMine?'active':'','','mine')+'</div>':'')+
 '<label>Что получит ИИ<textarea id="shareText" rows="8">'+h(lessonText(c,shareMine))+'</textarea></label><p class="help">Текст можно сократить. Пока ты не отправишь его сам, он остаётся здесь.</p>'+
 (phone?btn('shareSend','Выбрать приложение','primary','share'):'')+
 '<h3>'+(phone?'Или скопировать и открыть':'Скопировать и открыть')+'</h3><div class="segs">'+apps.map(([n],i)=>btn('shareOpen',n,'','',String(i))).join('')+'</div>')
}
function confirmAnalysis(){
 modal('Отправить на проверку?','<p class="muted">Получатель · '+h(ai().label)+'</p><p class="big" lang="'+h(lang)+'">'+h(aiSource.text)+'</p><p>Модель получит только эту реплику и инструкцию по проверке грамматики.</p>'+btn('confirmAI','Отправить эту реплику','primary','ai')+btn('close','Отмена','link'))
}
function confirmSend(){
 modal('Отправить в '+ai().recipient+'?','<p>Получатель · '+h(ai().label)+'</p><p>Будет отправлено: твоё сообщение, до 10 предыдущих сообщений этого занятия и инструкция преподавателя ('+h(langInfo().name)+').</p><p class="help">Аудио, история разговоров и словарь не отправляются. Обработка подчиняется правилам этого сервера.</p>'+btn('confirmSend','Отправить','primary','send')+btn('close','Отмена','link'))
}
async function runAI(grammar){
 if(request)throw Error('Дождись ответа или отмени предыдущий запрос')
 const input=grammar?aiSource?.text:field('question')
 if(!input)throw Error('Введи текст')
 const msg={role:'user',content:input}
 const system=grammar?await inspectPrompt(lang,langInfo().name):await teacherPrompt(lang,langInfo().name)
 const messages=[{role:'system',content:system},...(grammar?[]:chat.slice(-10)),msg]
 const ctrl=new AbortController();request=ctrl
 const timeout=setTimeout(()=>ctrl.abort(),45000)
 if(grammar)modal('Проверяю фразу…',btn('cancel','Отменить','secondary'))
 else{aiDraft=input;render()}
 try{
   const content=await ai().send(messages,key,ctrl.signal)
   if(request!==ctrl||ctrl.signal.aborted)return
   if(grammar){
     if(row()?.id!==aiSource.row||current()?.id!==aiSource.chat||!sheet.open)return
     const result=parseLesson(content,input)
     if(result)propose(result)
     else modal('Проверка завершена','<p>Модель не нашла явной грамматической ошибки.</p>'+btn('close','Готово','primary'))
   }else{
     chat.push(msg,{role:'assistant',content})
     chat=chat.slice(-20);aiDraft=''
   }
 }catch(e){
   if(request===ctrl){
     const message=ctrl.signal.aborted?'Время ожидания истекло':e instanceof TypeError?'Нет ответа. Проверь адрес, CORS и что сервер запущен.':e.message
     if(grammar)modal('Не удалось проверить','<p>'+h(message)+'</p>'+btn('close','Закрыть'))
     else notify(message)
   }
 }finally{
   clearTimeout(timeout)
   if(request===ctrl){request=null;if(page==='ai'){render();window.scrollTo(0,document.body.scrollHeight)}}
 }
}
function cancel(){request?.abort();request=null}
function wordEditor(){
 modal('Новое слово',input('newKey',langInfo().name)+'<label>Перевод<textarea id="newMeaning" maxlength="600"></textarea></label>'+btn('insert','Добавить','primary'))
}
let pendingImport
function transfer(){
 modal('Перенос на другое устройство','<p class="muted">Сохрани файл, передай его на другое устройство и открой там в этом же разделе.</p>'+
 '<label class="row"><input type="checkbox" id="withWords" checked>Словарь и прогресс · '+db.words.length+'</label>'+
 '<label class="row"><input type="checkbox" id="withLessons">Мои исправления · '+db.lessons.length+'</label>'+
 '<p class="help">В файл попадут все языки. Разговоры и настройки остаются здесь.</p>'+
 btn('exportStudy','Сохранить файл','primary','down')+
 btn('import','Открыть файл с другого устройства','secondary'))
}
function exportStudy(words,grammar,list=db.words){
 const json=studyFile({...db,words:list},words,grammar,notify)
 const url=URL.createObjectURL(new Blob([json],{type:'application/json'}))
 const a=document.createElement('a');a.href=url;a.download=grammar?'Habla-study.json':'habla-'+lang+'-ru.json'
 document.body.append(a);a.click();a.remove()
 setTimeout(()=>URL.revokeObjectURL(url),30000)
}
async function previewImport(x){
 if(x.files[0].size>5000000)throw Error('Файл больше 5 МБ')
 const data=await x.files[0].text()
 if(!sheet.open||!x.isConnected)return
 let file
 try{file=JSON.parse(data)}catch{throw Error('Не удалось прочитать JSON')}
 const added=previewStudy(db,file)
 if(!added.words.length&&!added.lessons.length){notify('Новых слов и заданий нет.');return}
 pendingImport=file
 modal('Проверь перед добавлением','<p>Новых слов · '+added.words.length+'<br>Заданий · '+added.lessons.length+'</p>'+
 (added.lessons.length?'<p class="muted">Каждая учебная фраза появится в истории как твоя. Подтверди авторство перед импортом.</p><details><summary>Показать фразы</summary>'+added.lessons.map(l=>'<p>'+h(l.source)+'</p>').join('')+'</details>':'')+
 '<p class="help">Совпадения пропускаются. Существующие записи и сроки повторения сохранятся.</p>'+
 btn('confirmImport',added.lessons.length?'Это мои фразы · Добавить':'Добавить слова','primary')+btn('close','Отмена','link'))
}
async function act(action,v,el){
 if(changingPack&&action!=='close')throw Error('Дождись завершения операции с пакетом.')
 if(storage.status.readOnly&&!readActions.has(action)&&!Object.hasOwn(allSections,action))throw Error('Только чтение. Изменения недоступны.')
 if(Object.hasOwn(allSections,action)){navigate(action);return}
 switch(action){
 case 'author':
   freeze()
   {
     const line=active?.rows.find(x=>x.id===v),tag=line?.voice
     if(!line)break
     const same=tag>0?active.rows.filter(x=>x.voice===tag&&!x.pinned).length:1
     modal('Кто это сказал?','<p class="big" lang="'+h(lang)+'">'+h(line.text)+'</p>'+
     btn('pinVoice','Это я','primary','mic',v+'|0')+btn('pinVoice','Это собеседник','secondary','dialog',v+'|'+(tag>0?tag:OTHER))+
     (same>1?'<p class="help">Этим голосом сказано несколько реплик. «Это я» подпишет их все.</p>':''))
   }
   break
 case 'pinVoice':{
   const [id,tag]=v.split('|'),line=active?.rows.find(x=>x.id===id)
   let ask=false
   if(line){
     const old=line.voice
     for(const x of bubbleRows.get(line)||[line]){
       pendingRows.delete(x);x.voice=Number(tag);x.pinned=true
       if(tag!=='0')voiceRun?.deny(x)
     }
     // The conversation is over, its voice may still be waiting to be saved.
     if(tag!=='0'&&!voiceRun)ownerEpoch++
     if(tag==='0'&&old>0&&voiceRun?.claim(old)){
       for(const x of active.rows)if(x.voice===old&&!x.pinned)x.voice=0
       ask=!voiceRun.remember
     }
     save()
   }
   sheet.close();follow=true;updateFeed(true)
   if(ask)modal('Запомнить твой голос?','<p>В следующем разговоре Habla подпишет тебя сама. На этом устройстве сохранятся только числа, не запись.</p>'+btn('keepVoice','Запомнить','primary','check')+btn('close','Только сейчас','link'))
   break
 }
 case 'keepVoice':if(voiceRun)voiceRun.remember=true;sheet.close();break
 case 'forgetVoice':ownerEpoch++;localStorage.removeItem('habla-owner-1');await voicePanel();break
 case 'voicePanel':await voicePanel();break
 case 'getVoice':await voiceAction(false);break
 case 'retrain':case 'cancelTraining':closeSetup();replacing=training=action==='retrain';await voicePanel();break
 case 'trainVoice':await voiceAction(true);break
 case 'eraseVoice':
   if(confirm('Удалить голосовой профиль и модель? История останется.')){
     ownerEpoch++;closeSetup();voiceReady=false;db.experiments={...db.experiments,voice:false};save();await removeVoice();if(page==='dialog')render();sheet.close();notify('Профиль и пакет удалены.')
   }break
 case 'close':closeSetup();downloading?.abort();discardVoice();sheet.close();break
 case 'packs':packsPanel();break
 case 'languages':languagesPanel();break
 case 'dialect':await chooseDialect(v);break
 case 'chooseLanguage':await chooseLanguage(v);break
 case 'getDictionary':
   if(await packGet(v)){
     if(sheet.open)sheet.close()
     notify('Словарь установлен.')
   }
   break
 case 'packGet':await packGet(v);break
 case 'packRemove':await packRemove(v);break
 case 'userRemove':await userRemove(v);break
 case 'applyUpdate':applyUpdate(true);break
 case 'checkUpdate':checkUpdate();break
 case 'aiPreset':{
   aiPreset=v
   for(const b of $('#presets').children)b.classList.toggle('active',b.dataset.v===v)
   $('#presetHint').textContent=presets[v].hint
   $('#url').value=db.ai?.preset===v&&db.ai.url?db.ai.url:presets[v].url
   break
 }
 case 'confirmSend':if(db.ai){db.ai.chatRecipient=ai().recipient;save()}sheet.close();await runAI(false);break
 case 'settings':settings();break
 case 'talk':case 'cinema':movie=action==='cinema';db.movie=movie;save();render();break
 case 'font':viewPanel();break
 case 'theme':
   db.theme=v;save();applyTheme()
   for(const b of el.parentNode.children){b.classList.toggle('active',b===el);b.setAttribute('aria-pressed',b===el)}
   break
 case 'prepare':
   if(downloading||active||catalogPending||!catalog||!build?.engine)return
   await resolveSpeech()
   await install(missingFor(lang),'Загрузка · '+langInfo().name,langInfo().name+' готов к работе без сети')
   break
 case 'cancelPartial':{
   if(active||downloading||!partialPack.length||!confirm('Удалить файлы незавершённой загрузки?'))break
   for(const s of partialPack)if(s.cache===packs.PACKS&&s.item.engine==='tinyasr')await packs.remove(s)
   await cleanupBase(partialPack)
   partialPack=[]
   await refreshPacks();settings();break
 }
 case 'start':case 'resume':if(pack)start();break
 case 'pause':stop(true);break
 case 'stop':stop();break
 case 'demo':demo();break
 case 'return':follow=true;updateFeed(true);break
 case 'dictate':dictate();break
 case 'stopVoice':stopVoice();break
 case 'reviewDraft':case 'fromChat':case 'manual':
   if(actingDemo)stop()
   if(active)throw Error('Сначала заверши разговор')
   modal('Проверить фразу','<label>Твоя фраза · '+h(langInfo().name)+'<textarea id="manual" lang="'+h(lang)+'" rows="4" maxlength="500" placeholder="'+h(ui().manual)+'"></textarea></label><p class="help">Пиши как умеешь, с ошибками. Фраза сохранится в истории.</p>'+btn('addManual','Продолжить','primary'))
   if(action==='reviewDraft'||(action==='fromChat'&&chat[v]?.role==='user')){
     const text=action==='reviewDraft'?aiDraft:chat[v].content
     $('#manual').value=text
     if(text.length>500)notify('Оставь одну фразу до 500 символов.')
   }
   break
 case 'addManual':{
   const text=field('manual')
   if(!normalize(text)||text.length>500)throw Error('Введи фразу до 500 символов')
   const c=newChat(false);c.studyPhrase=true;c.rows.push({id:id(),role:'me',spoken:text,text})
   db.chats.unshift(c);save();selected=c.rows[0].id;openHistory(c,true);editRow();break
 }
 case 'lookup':case 'expression':if(el.closest('#feed')){resume=follow;freeze()}lookup(v,el.dataset.group,action==='expression'||!!el.closest('.speech'),selectFrom(el));break
 case 'chooseEnd':chooseEnd();break
 case 'endAt':{
   const {start,words}=selection,end=Number(v)
   const term=words.slice(Math.min(start,end),Math.max(start,end)+1).map(normalize).join(' ')
   if(!term||term.length>120)throw Error('Выбери фразу покороче')
   lookup(term,term,start!==end,selection)
   break
 }
 case 'star':{
   const word=saved(v)
   if(!word)break
   word.favorite=!word.favorite
   el.setAttribute('aria-pressed',String(word.favorite));el.textContent=word.favorite?'★':'☆'
   save()
   if(page==='words')$('#wordsList').innerHTML=wordsList()
   break
 }
 case 'newWord':wordEditor();break
 case 'insert':case 'saveWord':case 'saveOnly':{
   const fresh=action==='insert'
   const k=fresh?normalize(field('newKey')):v, meaning=field(fresh?'newMeaning':'meaning')
   if(meaning.length>600)throw Error('Сократи перевод до 600 символов для переноса занятий.')
   if(!k||!meaning||k.length>120)throw Error('Нужны слово и перевод')
   const existing=saved(k)
   if(fresh&&existing)throw Error('Уже есть в словаре')
   const record=existing||{key:k,lang,level:0,due:0,favorite:false}
   if(!fresh){record.level=$('#level').selectedIndex;record.scheduled=action==='saveOnly'?false:($('#schedule')?.checked??true)}
   record.meaning=meaning
   if(!record.lemma)record.lemma=dict[k]?.[0]||k
   if(fresh)record.scheduled=true
   if(!existing)db.words.unshift(record)
   save();sheet.close();if(follow||!active||page!=='dialog')refresh();if(!blocked)notify(record.scheduled?'В словарике · '+k:'Сохранено');break
 }
 case 'deleteWord':
   if(confirm('Удалить слово и прогресс?')){db.words=db.words.filter(w=>!(w.key===v&&(w.lang||'es')===lang));save();sheet.close();refresh()}break
 case 'favorites':favorites=!favorites;wordLimit=50;render();break
 case 'moreWords':wordLimit+=50;$('#wordsList').innerHTML=wordsList();break
 case 'cardOptions':cardOptions();break
 case 'cardApply':db.written=$('#written').checked;db.reverse=$('#reverse').selectedIndex===1;save();sheet.close();render();break
 case 'import':modal('Добавить из файла','<p>Выбери файл, сохранённый в Habla. Перед добавлением покажем, что внутри.</p><input type="file" id="file" accept=".json,application/json">');break
 case 'export':exportStudy(true,false,matchingWords());break
 case 'transfer':transfer();break
 case 'exportStudy':exportStudy($('#withWords').checked,$('#withLessons').checked);break
 case 'confirmImport':{
   if(active||dictation)throw Error('Сначала заверши разговор.')
   if(blocked||!pendingImport)throw Error('Не удалось добавить данные')
   const added=previewStudy(db,pendingImport)
   const candidate=withStudy(db,added)
   try{await storage.save(candidate)}
   catch{throw Error('Недостаточно места. Данные не изменены.')}
   // A late answer about a voice may have saved the old data meanwhile.
   db=candidate;save();index();pendingImport=null;sheet.close();refresh()
   notify('Добавлено слов · '+added.words.length+', заданий · '+added.lessons.length)
   break
 }
 case 'openHistory':case 'latest':{
   const c=db.chats.find(c=>c.id===v)
   if(c)openHistory(c,action==='latest')
   break
 }
 case 'navHistory':navigate('history');break
 case 'shareAI':shareMine=false;sharePanel();break
 case 'shareScope':shareMine=v==='mine';sharePanel();break
 case 'shareSend':try{await navigator.share({text:field('shareText')})}catch(e){if(e.name!=='AbortError')throw Error('Не удалось открыть список приложений. Скопируй текст ниже.')}break
 case 'shareOpen':{
   const page=apps[+v];if(!page)break
   // Open first: Safari allows a new tab only straight from the tap.
   const copied=navigator.clipboard.writeText(field('shareText'))
   window.open(page[1],'_blank','noopener')
   await copied.then(()=>notify('Скопировано. Вставь текст в '+page[0]+'.'),()=>{throw Error('Не удалось скопировать. Выдели текст вручную.')})
   break
 }
 case 'historyBack':detail=null;render();window.scrollTo(0,0);break
 case 'scope':historyScope=v;render();break
 case 'prevRows':case 'nextRows':position=Math.max(0,position+(action==='prevRows'?-pageSize:pageSize));showPosition(null);break
 case 'nextMatch':case 'prevMatch':{
   const hits=matches(current())
   if(hits.length){
     matchIndex=(matchIndex+(action==='nextMatch'?1:-1)+hits.length)%hits.length
     position=Math.floor(hits[matchIndex]/pageSize)*pageSize
     showPosition(hits[matchIndex])
   }
   break
 }
 case 'removeChat':if(current()!==active&&confirm('Удалить запись? Слова сохранятся.')){const c=current(),n=db.lessons.filter(l=>l.chat===c.id).length;removeChat(db,c,{lessons:n>0&&confirm('Удалить и связанные задания ('+n+')? «Отмена» оставит задания с их исходной фразой.')});save();navigate('history')}break
 case 'editRow':{
   const back=lessonSelected?.source
   selected=v;editRow()
   if(back){role='me';$('#spoken').value=back;showRole()}
   break
 }
 case 'role':
   role=v;showRole();break
 case 'mark':
   if(db.lessons.some(l=>l.row===row()?.id)&&(role!=='me'||field('spoken')!==row()?.spoken)&&!confirm('Изменение удалит связанное задание и его прогресс. Продолжить?'))break
   if(role!=='me')ownerEpoch++ // «Not me» also stops a voice that is about to be remembered.
   mark(db,current(),current().rows.indexOf(row()),role,field('spoken'));save();sheet.close();matchIndex=0;render();break
 case 'myRows':myRows();break
 case 'confirmMine':confirmMine();break
 case 'myFix':{
   selected=v;const r=row(),fix=r&&suggestion(r.spoken||r.text)
   if(fix){role='me';propose(fix)}
   break
 }
 case 'suggest':{
   if(role!=='me'||!field('spoken'))throw Error('Проверь фразу')
   const l=suggestion(field('spoken'))
   if(l)propose(l)
   else notify('Встроенные правила не нашли явной правки. Можно спросить ИИ или добавить свой вариант.')
   break
 }
 case 'custom':
   if(!field('spoken'))throw Error('Введи фразу')
   lessonSelected={source:field('spoken')}
   modal('Своё исправление','<p>'+h(lessonSelected.source)+'</p>'+input('correct','Исправленная фраза')+input('note','Что запомнить')+btn('confirmCustom','Дальше','primary'));break
 case 'confirmCustom':{
   const correction=field('correct'), source=lessonSelected.source
   if(!normalize(correction)||normalize(correction)===normalize(source))throw Error('Введи исправленный вариант')
   propose({topic:'Свои исправления',correction,source,note:field('note'),questions:[[source,correction]]});break
 }
 case 'addLesson':{
   const r=row(),c=current()
   if(!r||role!=='me'||c.movie)throw Error('Проверь автора')
   mark(db,c,c.rows.indexOf(r),'me',lessonSelected.source)
   const same=db.lessons.find(l=>l.row===r.id&&l.correction===lessonSelected.correction&&l.note===lessonSelected.note&&JSON.stringify(l.questions)===JSON.stringify(lessonSelected.questions))
   if(!same){
     db.lessons=db.lessons.filter(l=>l.row!==r.id)
     db.lessons.unshift({...lessonSelected,id:id(),row:r.id,chat:c.id,lang:c.lang||lang,due:0})
   }
   save();tab='Сегодня';navigate('study');break
 }
 case 'removeLesson':if(confirm('Убрать это задание и его прогресс?')){db.lessons=db.lessons.filter(l=>l.id!==v);save();render()}break
 case 'tab':tab=v;render();break
 case 'practice':begin(daily(db));break
 case 'retry':begin(task.difficult,true);break
 case 'tricky':begin(myLessons().filter(l=>l.attempts&&l.streak===0),true);break
 case 'free':begin([...myLessons(),...myWords().filter(w=>w.scheduled!==false)].sort((a,b)=>a.due-b.due),true);break
 case 'enroll':{
   const entry=saved(v)
   if(entry){entry.scheduled=true;entry.due=0;save();render()}
   break
 }
 case 'coach':{
   if(request)throw Error('Сначала дождись ответа ИИ.')
   const l=db.lessons.find(x=>x.id===v)
   if(!l)break
   aiDraft='Дай новый пример на тему «'+l.topic+'». Задай один вопрос на языке «'+langInfo().name+'», дождись моего ответа и объясни ошибку по-русски.'
   navigate('ai');$('#question').focus();break
 }
 case 'accent':{
   const el=$('#answer')
   if(el&&el.value.length<800){el.setRangeText(v,el.selectionStart,el.selectionEnd,'end');el.focus()}
   break
 }
 case 'reveal':task.answer='';task.ok=false;task.correct=false;task.shown=true;render();break
 case 'lesson':begin(db.lessons.filter(l=>l.id===v),db.lessons.find(l=>l.id===v)?.due>Date.now());break
 case 'check':{
   const q=task.queue[task.i].questions?.[task.q]
   if(q){
     const answer=field('answer')
     if(!normalize(answer))throw Error('Введи ответ')
     task.answer=answer;task.correct=normalize(answer)===normalize(q[1]);task.ok=task.ok&&task.correct
   }else if(db.written){task.answer=field('answer');if(!task.answer)throw Error('Введи перевод или нажми «Не помню».')}
   task.shown=true;render();break
 }
 case 'next':advance(task.ok);break
 case 'again':case 'remember':case 'difficult':case 'easy':advance(action!=='again',action);break
 case 'endPractice':task=null;render();break
 case 'configure':configure();break
 case 'connect':{
   const config=aiSettings(aiPreset,field('url'),field('model'))
   if(db.ai?.url===config.url)config.chatRecipient=db.ai.chatRecipient||''
   cancel();db.ai=config;key=field('secret');chat=[];save()
   if(aiSource&&aiSource.row===row()?.id){confirmAnalysis();break}
   sheet.close();refresh();notify('Настройки сохранены. Проверка при первом запросе.');break
 }
 case 'disconnect':cancel();db.ai=null;chat=[];key='';save();sheet.close();if(page==='ai')navigate('dialog');else refresh();break
 case 'say':replyBook();break
 case 'category':
   category=v;replyQuery='';$('#replyInput').value=''
   for(const button of $('.categories').children)button.classList.toggle('selected',button.dataset.v===v)
   $('#replies').innerHTML=replyResults();$('#replies').scrollTop=0;break
 case 'copyReply':
   try{await navigator.clipboard.writeText(v);el.textContent='Скопировано'}
   catch{notify('Выдели испанскую фразу и скопируй вручную.')}
   break
 case 'saveReply':{
   const term=normalize(v),meaning=translation(v)
   if(!term||!meaning)break
   if(!saved(term)){db.words.unshift({key:term,lang,meaning,favorite:false,scheduled:true,level:0,due:0});save()}
   if(!blocked)el.textContent='В словаре'
   break
 }
 case 'askReply':
   if(request)throw Error('Дождись ответа на предыдущий запрос.')
   aiDraft='Переведи на аргентинский испанский, дай только готовую фразу. '+field('replyInput')
   navigate('ai');$('#question').focus();break
 case 'topic':aiDraft=v;$('#question').value=v;$('#question').focus();break
 case 'send':
   if(!ai().ready)configure()
   else if(!field('question'))throw Error('Введи текст')
   else if(db.ai.chatRecipient!==ai().recipient)confirmSend()
   else await runAI(false)
   break
 case 'analyse':askToAnalyse();break
 case 'confirmAI':await runAI(true);break
 case 'clearAi':cancel();chat=[];aiDraft='';render();break
 case 'cancel':cancel();sheet.close();refresh();break
 case 'wipe':
   if(!active&&confirm('Удалить все записи, книги, слова, задания и настройки Habla?')){
     ownerEpoch++;closeSetup();endVoices(true);voiceReady=false;await removeVoice();cancel()
     mt?.close();mt=null;mtReady=false
     await storage.wipe();db=empty();applyTheme();lang=db.language;timing=null;movie=false;blocked=false;banner();chat=[];key='';aiDraft='';favorites=false;subset='Все слова';order='Недавние';historyScope='Все';aiSource=lessonSelected=null;save()
     await packs.removeUserFiles()
     await refreshPacks();navigate('dialog')
   }break
 }
}
function refresh(){
 phrasing();if(page==='dialog'&&active)updateFeed(true);else render()}
document.addEventListener('click',e=>{
 const hint=e.target.closest('small[data-group]')
 if(hint){if(hint.closest('#feed')){resume=follow;freeze()}lookup(hint.dataset.group,undefined,true);return}
 const b=e.target.closest('button[data-a]')
 if(b)act(b.dataset.a,b.dataset.v,b).catch(error=>notify(error.message))
})
document.addEventListener('keydown',e=>{
 if(e.target.id==='answer'&&e.key==='Enter'&&!e.isComposing){e.preventDefault();$('[data-a=check]')?.click()}
})
document.addEventListener('input',e=>{
 const x=e.target
 if(x.id==='replyInput'){replyQuery=x.value;$('#replies').innerHTML=replyResults();$('#replies').scrollTop=0}
 if(x.id==='wordFilter'){wordFilter=x.value;wordLimit=50;$('#wordsList').innerHTML=wordsList()}
 if(x.id==='query'){query=x.value;$('#historyList').innerHTML=historyList()}
 if(x.id==='question')aiDraft=x.value
 if(!storage.status.readOnly&&!changingPack&&x.id==='font'){db.font=Number(x.value);document.documentElement.style.setProperty('--font',x.value+'px');placeAll(document);save()}
})
document.addEventListener('change',async e=>{
 const x=e.target
 if(changingPack||storage.status.readOnly&&!['subset','order','withWords','withLessons'].includes(x.id)){
   if(sheet.open)sheet.close()
   render();notify(changingPack?'Дождись завершения операции с пакетом.':'Только чтение. Изменения недоступны.');return
 }
 if(x.id==='voiceLength'&&!voiceSetup&&!vectors.length&&rounds.includes(+x.value)){lengthChoice=+x.value;await voicePanel()}
 if(x.id==='subset'||x.id==='order'){subset=$('#subset').value;order=$('#order').value;wordLimit=50;$('#wordsList').innerHTML=wordsList()}
 if(x.name==='mode'){db.mode=x.value;save();refresh();mtFailed=false;phrasing();if($('#preview')){$('#preview').innerHTML=sample();placeAll(panel);phraseAll(panel);$('#phrasePack').innerHTML=phrasePack()}}
 if(x.id==='timing'){db.timing=x.checked;save();refresh()}
 if(x.id==='file'&&x.files[0]){
   try{await previewImport(x)}catch(e){notify(e.message)}
 }
 if(x.name==='speechModel')await chooseModel(x.value)
 if(x.id==='expVoice'){
   db.experiments={...db.experiments,voice:x.checked};save()
   if(!x.checked)closeSetup()
   if(!active&&page==='dialog')render()
 }
 if(x.id==='retention'){
   const before=db.retention
   db.retention=x.value
   const days=Number(x.value),cutoff=Date.now()-days*86400000
   const count=days?db.chats.filter(c=>c!==active&&c.date<cutoff).length:0
   if(db.retention==='session'&&before!=='session'&&db.chats.length&&!confirm('Убрать всю историю с диска? До закрытия она останется в памяти. Слова и задания сохранятся.')){db.retention=before;x.value=before;return}
   if(count&&!confirm('Удалить записей старше срока · '+count+'? Слова в словаре и фразы с заданиями сохранятся.')){db.retention=before;x.value=before;return}
   if(db.retention!=='session')expire()
   save();if(!sheet.open)render()
 }
 if((x.id==='modelFile'||x.id==='dictFile')&&x.files[0]){
   try{await importPack(x.id==='modelFile'?'model':'dictionary',x.files[0])}
   catch(e){if($('#packProgress'))$('#packProgress').textContent='';notify(e.message)}
   finally{x.value=''}
 }
})
sheet.addEventListener('close',()=>{if(sheet.open)return;closeSetup();downloading?.abort();discardVoice(); if($('#panel [data-a=cancel]'))cancel(); selection=pendingImport=aiSource=lessonSelected=null;panel.replaceChildren();if(resume){resume=false;follow=true}if(page==='dialog'&&follow)updateFeed(true)})
// A tap outside closes the card or sheet.
sheet.addEventListener('click',e=>{if(e.target===sheet&&!downloading&&!voiceSetup&&!dictation)sheet.close()})
document.addEventListener('visibilitychange',()=>{if(document.hidden){if(voiceSetup){closeSetup();sheet.close()}if(capture)stop(true);if(dictation)stopVoice()}})
window.addEventListener('pagehide',()=>{
 closeSetup();endVoices(true);discardVoice();sheet.close()
 if(capture||state==='paused'){
   // pagehide may precede the worker's final reply. Preserve only the
   // outstanding text and mark it explicitly as unconfirmed.
   if(capture&&steady.last)draft=steady.last
   if(capture&&active&&draft.trim()&&!actingDemo&&db.retention!=='session'){
     active.rows.push({id:id(),text:draft,role:'unknown',provisional:true})
     if(!db.chats.includes(active))db.chats.unshift(active)
     save()
   }
   capture?.close();capture=null;active=null;draft='';pauseAfter=false;state='idle';render()
 }
 if(!storage.status.readOnly&&db.retention==='session'){
   db.chats=[];detail=selected=lessonSelected=aiSource=null
   render()
 }
 cancel();key=''
})
window.addEventListener('pageshow',e=>{if(e.persisted)location.reload()})
// Packs: the catalog and build manifest decide files, sizes and hashes.
const packState=new Map()
const pairLabel=()=>pair()
function dictMessage(){
 return {ready:'установлен',loading:'загружается…',missing:'не загружен',none:'словаря нет · перевод слов недоступен',error:'не удалось открыть'}[dictState]||''
}
function dictButton(){
 const d=packs.dictionaryFor(lang,catalog)
 return d&&dictState==='missing'?btn('getDictionary','Скачать словарь '+packs.size(d.bytes),'secondary','down','d:'+d.item.id):''
}
function dictNote(){
 return dictState==='missing'||dictState==='none'?'<p class="help">Словарь '+h(pair())+' · '+h(dictMessage())+'</p>'+dictButton():''
}
let dictionaryLoaded=Promise.resolve(),dictionaryRevision=0
function loadDictionary(code=lang){
 return dictionaryLoaded=readWords(code,++dictionaryRevision)
}
async function readWords(code,revision){
 dictState='loading';dict={};dictNames=[]
 const names=[],overrides=new Set()
 let base=null,missing=false
 try{
   const d=packs.dictionaryFor(code,catalog)
   if(d){
     if(packs.bundled(d,build)||await packs.installed(d)||await packs.previousDictionary(d))base=await packs.readDictionary(d,build)
     if(!base)missing=true
     else names.push(d.name+' ('+(packs.bundled(d,build)?'встроенный':'из каталога')+')')
   }
   const local=packs.dialectsFor(code,catalog).find(x=>x.item.id===db.dialects[code])
   // An unavailable extension must not discard the main dictionary.
   async function supplement(name,read,regional=false){
     try{
       const entries=await read()
       if(!entries||!Object.values(entries).every(v=>Array.isArray(v)&&typeof v[1]==='string'&&v[1].trim()))throw Error()
       for(const [k,pair] of Object.entries(entries)){
         overrides.add(k)
         // Dialect leads, but retain other meanings (plata: money and silver).
         if(regional&&!k.includes(' ')&&Object.hasOwn(base||{},k)){
           const alternatives=[...new Set((pair[1]+' · '+base[k][1]).split(' · '))]
           pair[1]=alternatives.slice(0,3).join(' · ').slice(0,600)
         }
       }
       base=Object.assign(base||{},entries);names.push(name)
     }catch{
       if(code===lang&&revision===dictionaryRevision)notify('Не удалось открыть дополнение «'+name+'».')
     }
   }
   if(local)await supplement(local.item.name,async()=>await packs.installed(local)?packs.readDictionary(local,null):null,true)
   for(const u of db.packs.dictionaries.filter(x=>x.from===code)){
     await supplement(u.name+' (свой)',()=>packs.userDictionary(u))
   }
 }catch{
   if(code===lang&&revision===dictionaryRevision){dictState='error';notify('Словарь не загружен. Перезагрузи страницу с подключением.')}
   return
 }
 if(code!==lang||revision!==dictionaryRevision)return
 dictNames=names;localKeys=overrides
 dict=base||{}
 dictState=base?'ready':missing?'missing':'none'
 refresh()
}
// Which recogniser serves the current language, and what is still missing.
async function resolveSpeech(){
 const code=lang
 const models=packs.modelsFor(code,catalog,db.packs)
 const vad=packs.vadSpec(catalog),engine=packs.engineSpec(build)
 const ok=async s=>!!s&&(await packs.installed(s)||!storage.status.readOnly&&await packs.adopt(s))
 let model=null
 // The user's choice first, then the catalog order.
 const chosen=db.speechModels?.[code]
 if(chosen)models.sort((a,b)=>(modelKey(b)===chosen)-(modelKey(a)===chosen))
 for(const m of models)if(await ok(m)){model=m;break}
 const vadOk=await ok(vad),engineOk=await ok(engine)
 for(const m of (catalog?.models||[]).filter(x=>x.engine==='tinyasr'))packState.set('m:'+m.id,await packs.installed(packs.catalogModel(catalog,m.id)))
 for(const m of models)if(m.cache===packs.USER_MODELS)packState.set('u:'+m.item.id,await packs.installed(m))
 for(const d of catalog?.dictionaries||[]){
   const spec=packs.dictionaryFor(d.from,catalog)
   const current=await packs.installed(spec)
   packState.set('d:'+d.id,current)
   packState.set('previous:'+d.id,!current&&!packs.bundled(spec,build)&&await packs.previousDictionary(spec))
 }
 packState.set('base',vadOk&&engineOk)
 const t=packs.translatorFor(code,catalog),have=new Set()
 for(const s of t?.list||[])if(await packs.installed(s))have.add(s.url)
 if(code!==lang)return
 mtHave=have;mtReady=!!t&&have.size===t.list.length
 noModel=!models.length||!vad
 pack=!!model&&vadOk&&engineOk
 engineStale=!!model&&vadOk&&!engineOk
 needed=pack||noModel?[]:[engineOk?null:engine,vadOk?null:vad,model?null:models[0]].filter(Boolean)
 recogniser=pack?{key:[engine.sha256,engine.url,model.cache,model.url,vad.url].join('|'),lang:code,model,
   files:{engine:[engine.cache,engine.url],model:[model.cache,model.url],vad:[vad.cache,vad.url]}}:null
 if(pack)partialPack=[]
 // 0.14 kept packs in a flat cache. Drop it once the new caches hold them.
 if(!storage.status.readOnly&&packState.get('base')&&[...packState].some(([k,v])=>k.startsWith('m:')&&v)&&await packs.legacyPresent())await packs.dropLegacy()
}
async function refreshPacks(){
 await resolveSpeech()
 await loadDictionary()
 if(!storage.status.readOnly&&pack&&!active&&!dictation&&page==='dialog')preheat(recogniser);else if(!pack)discardWarm()
 if(!active)render()
 // A new release can change only the engine (under 1 MB). Fetch it quietly.
 if(!storage.status.readOnly&&engineStale&&navigator.onLine&&!downloading&&!active)install(needed,null,null).catch(()=>{})
}
async function install(list,heading,done,dictionaryOnly=false){
 if(!build?.engine||!catalog)throw Error('Каталог пакетов недоступен. Перезагрузи страницу.')
 if(downloading){if(dictionaryOnly)notify('Дождись завершения текущей загрузки.');return}
 if((active&&!dictionaryOnly)||!list.length||storage.status.readOnly)return
 if(dictionaryOnly)notify('Загрузка словаря…')
 const ctl=downloading=new AbortController()
 const show=msg=>{if($('#loading'))$('#loading').textContent=msg;else if($('#packProgress'))$('#packProgress').textContent=msg}
 if(heading)modal(heading,'<p id="loading">Подготовка…</p><p class="muted">'+h(list.map(x=>x.name+(x.bytes?' · '+packs.size(x.bytes):'')).join(' · '))+'</p><p class="help">Оставь вкладку открытой. Микрофон включается отдельно. При отмене проверенные файлы останутся до продолжения или удаления пакета.</p>'+btn('close','Отменить загрузку'))
 try{
   await packs.download(list,show,ctl.signal,s=>{if(heading)partialPack.push(s)})
   storage.persist()
   if(dictionaryOnly){
     packState.set('d:'+list[0].item.id,true)
     await loadDictionary()
     return dictState==='ready'
   }
   await resolveSpeech()
   if(heading&&$('#loading'))sheet.close()
   await refreshPacks()
   if(done)notify(done)
 }catch(e){
   if(ctl.signal.aborted)return
   if(heading)modal('Загрузка прервана',btn('prepare','Повторить','primary','down')+(partialPack.length?btn('cancelPartial','Удалить файлы пакета','link'):''))
   if(e.name==='QuotaExceededError')throw Error('Не хватает места для пакета.')
   if(e instanceof TypeError)throw Error('Проверь соединение и попробуй ещё раз.')
   throw e
 }finally{
   if(downloading===ctl)downloading=null
 }
}
async function cleanupBase(only=null){
 // The engine and VAD serve every model. Remove them with the last model.
 const left=[...(catalog?.models||[]).filter(m=>m.engine==='tinyasr').map(m=>packs.catalogModel(catalog,m.id)),...db.packs.models.map(packs.userModel)]
 for(const m of left)if(await packs.installed(m))return
 for(const s of [packs.vadSpec(catalog),packs.engineSpec(build)])if(s&&(!only||only.some(x=>x.cache===s.cache&&x.url===s.url)))await packs.remove(s)
}
async function packGet(v){
 const [kind,pid]=[v.slice(0,1),v.slice(2)]
 let list
 if(kind==='m')list=[packs.engineSpec(build),packs.vadSpec(catalog),packs.catalogModel(catalog,pid)]
 else if(kind==='t')list=packs.translatorFor(pid,catalog)?.list||[]
 else{const d=(catalog?.dictionaries||[]).find(x=>x.id===pid);list=[d&&packs.dictionaryFor(d.from,catalog)]}
 list=list.filter(Boolean)
 if(!list.length)throw Error('Пакет не найден в каталоге')
 try{return await install(list,null,'Пакет установлен',kind==='d')}
 finally{if(sheet.open&&$('#preview'))viewPanel();else if(sheet.open&&$('#packProgress'))packsPanel()}
}
async function packRemove(v){
 if(active)throw Error('Сначала заверши разговор')
 const [kind,pid]=[v.slice(0,1),v.slice(2)]
 if(kind==='m'){
   const m=packs.catalogModel(catalog,pid)
   if(!m||!confirm('Удалить модель речи? Языки: '+(m.item.languages||[]).join(', ')+'.'))return
   await packs.remove(m);await cleanupBase()
 }else if(kind==='t'){
   // Other languages share the engine and English → Russian weights.
   const neededElsewhere=new Set()
   for(const code of Object.keys(catalog.translator.routes)){
     if(code===pid||code==='en')continue
     const files=packs.translatorFor(code,catalog).list
     if((await Promise.all(files.map(packs.installed))).every(Boolean)){
       for(const file of files)neededElsewhere.add(file.url)
     }
   }
   const remove=packs.translatorFor(pid,catalog).list.filter(f=>!neededElsewhere.has(f.url))
   if(!remove.length)return notify('Английский перевод нужен другим установленным языкам. Сначала удали их перевод фраз.')
   const message=neededElsewhere.size?'Общие файлы других языков останутся.':'Будут удалены и общие файлы английского перевода.'
   if(!confirm('Удалить перевод фраз? '+message+' Словари останутся.'))return
   for(const file of remove)await packs.remove(file)
   mt?.close();mt=null
 }else{
   const d=(catalog?.dictionaries||[]).find(x=>x.id===pid)
   if(!d||!confirm('Удалить словарь '+d.from.toUpperCase()+' → RU? Твои слова останутся.'))return
   await packs.remove(packs.dictionaryFor(d.from,catalog))
 }
 await refreshPacks();packsPanel()
}
async function changePack(kind,entry,adding){
 const field=kind==='model'?'models':'dictionaries'
 const list=db.packs[field]
 const next={...db.packs,[field]:adding?[...list,entry]:list.filter(x=>x!==entry)}
 changingPack=true
 try{
   // Publish metadata after the cache write. Retire bytes only after the
   // deletion is durable. No other UI writes can interleave this commit.
   try{await storage.save({...db,packs:next})}
   catch(e){
     if(adding)await packs.removeUser(kind,entry)
     throw Error(failedSave)
   }
   db.packs=next
   if(!adding)try{await packs.removeUser(kind,entry)}
   catch{
     db.packs[field]=list
     await storage.save(db)
     throw Error('Не удалось удалить файл пакета.')
   }
 }finally{changingPack=false}
}
async function userRemove(v){
 if(active)throw Error('Сначала заверши разговор')
 const [kind,pid]=[v.slice(0,1),v.slice(2)]
 const list=kind==='m'?db.packs.models:db.packs.dictionaries
 const entry=list.find(x=>x.id===pid)
 if(!entry||!confirm('Удалить «'+entry.name+'»? Твои слова и история останутся.'))return
 await changePack(kind==='m'?'model':'dictionary',entry,false)
 if(kind==='m')await cleanupBase()
 if(catalog&&!allLanguages().some(l=>l.code===lang))await setLanguage('es')
 await refreshPacks();packsPanel()
}
async function importPack(kind,file){
 if(active||downloading||changingPack)throw Error('Сначала заверши разговор или загрузку')
 changingPack=true
 try{await importChecked(kind,file)}finally{changingPack=false}
}
async function importChecked(kind,file){
 const show=msg=>{if($('#packProgress'))$('#packProgress').textContent=msg}
 if(kind==='dictionary'){
   show('Проверяю словарь…')
   const d=await packs.importDictionary(file,id())
   await changePack(kind,d,true)
 }else{
   const base=[packs.engineSpec(build),packs.vadSpec(catalog)].filter(Boolean)
   if(base.length<2)throw Error('Каталог пакетов недоступен. Открой Habla с подключением.')
   show('Готовлю движок и детектор речи…')
   const ctl=downloading=new AbortController()
   try{await packs.download(base,show,ctl.signal)}finally{if(downloading===ctl)downloading=null}
   show('Проверяю модель…')
   const m=await packs.importModel(file,id(),{engine:[base[0].cache,base[0].url],vad:[base[1].cache,base[1].url]})
   await changePack(kind,m,true)
 }
 storage.persist()
 show('')
 await refreshPacks()
 packsPanel()
 notify(kind==='model'?'Модель добавлена':'Словарь добавлен')
}
const modelKey=m=>m.cache===packs.USER_MODELS?'user:'+m.url:'catalog:'+m.item.id
async function chooseModel(key){
 if(active||dictation||capture)throw Error('Сначала заверши разговор')
 const m=packs.modelsFor(lang,catalog,db.packs).find(x=>modelKey(x)===key)
 if(!m)return
 db.speechModels={...db.speechModels,[lang]:key};save()
 discardWarm();await refreshPacks()
 if(sheet.open)packsPanel()
 notify(pack&&modelKey(recogniser.model)===key?'Распознаёт '+recogniser.model.name:'Модель выбрана. Её нужно скачать.')
}
async function setLanguage(code){
 if(active||dictation||capture)throw Error('Сначала заверши разговор')
 if(!allLanguages().some(l=>l.code===code))throw Error('Язык недоступен')
 lang=code;db.language=code;detail=task=null;save();index()
 mt?.close();mt=null;mtReady=mtFailed=false;pack=false;needed=[];noModel=false;recogniser=null;dict={};dictNames=[];dictState='loading'
 discardWarm()
 render()
 await refreshPacks()
}
// Install in the background. Recheck safety after writes and activation.
let registration=null,offlineError='',updateText='Автообновление при открытии Habla.'
let pendingReload=false,reloading=false,manual=false,touched=false,updateTimer,checking=false
const updateReady=()=>pendingReload||!!registration?.waiting
const idle=()=>state==='idle'&&!active&&!capture&&!dictation&&!voiceSetup&&!changingPack&&!downloading&&!request&&!blocked
const safeScreen=()=>page==='dialog'&&!sheet.open&&!touched&&!chat.length&&!aiDraft&&!key&&!(db.retention==='session'&&db.chats.length)
function updateActions(){
 return updateReady()?btn('applyUpdate','Обновить'):btn('checkUpdate','Проверить обновления')
}
function showUpdate(message){
 $('#update').hidden=!updateReady()||page!=='dialog'||!idle()||movie
 if(!message)return
 updateText=message
 if($('#updateStatus')){
   $('#updateStatus').textContent=message
   $('#updateActions').innerHTML=updateActions()
 }
}
function resumeUpdates(){
 touched=false
 clearTimeout(updateTimer)
 if(updateReady())updateTimer=setTimeout(()=>applyUpdate(false),800)
}
for(const event of ['pointerdown','keydown','input','click'])document.addEventListener(event,()=>{touched=true;manual=false},true)
async function applyUpdate(explicit){
 await startup
 await storage.settled()
 if(reloading||document.hidden||!updateReady())return
 if(!idle()){if(explicit)notify('Заверши текущую операцию перед обновлением.');return}
 if(!explicit&&!safeScreen())return
 if(pendingReload){reloading=true;location.reload();return}
 manual=explicit
 registration.waiting.postMessage(explicit?'skipWaiting':'autoUpdate')
}
function readyToUpdate(){
 showUpdate('Обновление готово. Можно установить сейчас.')
 if(!touched)resumeUpdates()
}
async function checkUpdate(){
 if(updateReady()){readyToUpdate();return}
 if(!navigator.onLine){showUpdate('Нет сети. Проверю обновления при подключении.');return}
 if(!registration){showUpdate('Проверка обновлений пока недоступна.');return}
 if(checking||registration.installing)return
 checking=true
 showUpdate('Проверяю обновления…')
 try{
   await registration.update()
   if(updateReady())readyToUpdate()
   else if(!registration.installing)showUpdate('Установлена последняя версия.')
 }catch{showUpdate('Не удалось проверить обновления. Попробуй позже.')}
 finally{checking=false}
}
if(!storage.status.readOnly&&storage.status.message)setTimeout(()=>notify(storage.status.message),300)
else if(storage.status.migrated)setTimeout(()=>notify('Данные перенесены в новое хранилище.'),300)
expire()
render()
applyTheme()
if('serviceWorker' in navigator){
 const controlledAtStart=!!navigator.serviceWorker.controller
 let controlled=controlledAtStart
 navigator.serviceWorker.addEventListener('controllerchange',()=>{
   if(controlled){
     pendingReload=true
     readyToUpdate()
     applyUpdate(manual)
   }
   controlled=true
 })
 navigator.serviceWorker.register('./sw.js',{scope:'./',updateViaCache:'none'}).then(reg=>{
   registration=reg
   const watch=()=>{
     const w=reg.installing
     if(!w)return
     showUpdate(controlled?'Загружаю обновление…':'Готовлю работу без сети…')
     w.addEventListener('statechange',()=>{
       if(w.state==='installed'&&controlled)readyToUpdate()
       if(w.state==='redundant'&&!updateReady())showUpdate('Не удалось загрузить обновление. Попробуй позже.')
     })
   }
   reg.addEventListener('updatefound',watch)
   watch()
   if(reg.waiting&&controlled)readyToUpdate()
   document.addEventListener('visibilitychange',()=>{if(!document.hidden){resumeUpdates();checkUpdate()}})
   window.addEventListener('online',checkUpdate)
   if(controlled)checkUpdate()
   return navigator.serviceWorker.ready
 }).then(()=>{offline=true;if(!controlledAtStart&&!updateReady()&&!registration.installing&&!checking)showUpdate('Автообновление при открытии Habla.')}).catch(e=>{
   showUpdate('Автообновление недоступно.')
   offlineError='Без сети Habla здесь не откроется. Открой её в обычной вкладке Safari или Chrome ('+(e?.name||'ошибка')+').'
   notify(offlineError)
 })
}else offlineError='В этом браузере Habla не откроется без сети. Подойдут Safari или Chrome.'
const startup=Promise.all([packs.loadCatalog().catch(e=>{notify(e.message);return null}),packs.loadBuild()]).then(async ([c,b])=>{
 catalog=c;build=b;catalogPending=false
 if(!storage.status.readOnly&&!allLanguages().some(l=>l.code===lang)&&catalog){lang='es';db.language='es'}
 index()
 if(db.experiments.voice)voiceReady=await readyVoice().catch(()=>false)
 await refreshPacks()
 if(sheet.open&&$('#settingsLanguage'))settings()
 else if(sheet.open&&$('[data-a=chooseLanguage]'))languagesPanel()
}).catch(e=>notify(e?.message||'Не удалось проверить пакеты'))
