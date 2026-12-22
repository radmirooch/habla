export const normalize=s=>s.toLowerCase().normalize('NFC').trim().replace(/\s+/gu,' ').replace(/^[¿¡"«]+|[¿¡.,;:!?…"»]+$/gu,'')
// Search folding drops accents but keeps ñ as a separate letter.
export const fold=s=>normalize(s).normalize('NFD').replace(/n\u0303/g,'ñ').replace(/[\u0300-\u036f]/g,'').normalize('NFC')
export const id=()=>crypto.randomUUID()
export const levels=['Новое','Не знаю','Узнаю','Знаю','Использую','Освоено']
export {empty} from './storage.js'
export function blocks(line,dict,personal,mode='Под словами'){
  const words=line.trim().split(/\s+/u).filter(Boolean), result=[]
  for(let i=0;i<words.length;){
    let block
    for(let n=mode==='По одному слову'?1:Math.min(6,words.length-i);n>0;n--){
      const part=words.slice(i,i+n)
      if(part.slice(0,-1).some(w=>/[.:,?!;]$/.test(w)))continue
      const key=part.map(normalize).join(' ')
      const saved=personal.get(key), pair=Object.hasOwn(dict,key)?dict[key]:null
      if(n>1&&!saved){
        if(!pair||mode==='Из словаря'||mode==='Оригинал')continue
        if(mode==='Незнакомые'&&part.some(w=>personal.has(normalize(w))))continue
      }
      block={source:part.join(' '),key,meaning:saved?.meaning||pair?.[1]||'',saved,words:part}
      break
    }
    result.push(block);i+=block.words.length
  }
  return result
}
const openEnds=new Set('el la los las un una unos unas de del al en a que para con sin por o y e su sus mi no se me te lo le es muy más'.split(' '))
const breaks=new Set('pero porque aunque mientras cuando entonces también después donde y sino'.split(' '))
const shortForms=new Set('sr. sra. dr. dra. ud. uds. srta. núm. ej. etc. av.'.split(' '))
// Same boundaries as CaptionSplitter.live on Mac, including partial hypotheses.
export function splitLine(text,limit=58){
  const rows=[], words=[]
  function flush(n=words.length){
    const s=words.splice(0,n).join(' ')
    if(/[\p{L}\p{N}]/u.test(s))rows.push(s)
  }
  for(const token of text.trim().split(/\s+/u)){
    if(/^[¿¡]/u.test(token))flush()
    if(words.length>=10||words.join(' ').length+1+token.length>limit){
      let cut=words.length
      if(cut>5){
        for(let i=cut-1;i>=5;i--){
          if(breaks.has(normalize(words[i]))&&!openEnds.has(normalize(words[i-1]))){cut=i;break}
        }
        while(cut>4&&openEnds.has(normalize(words[cut-1])))cut--
      }
      flush(cut)
      if(words.join(' ').length+1+token.length>limit)flush()
    }
    words.push(token)
    const end=token.toLowerCase().replace(/[»”’"')\]]+$/u,'')
    if(/[?!…;]$/u.test(end)||(/[,:—]$/u.test(end)&&words.length>=3)||
      (end.endsWith('.')&&!shortForms.has(end)&&!/^\p{L}\.$/u.test(end)))flush()
  }
  flush()
  return rows
}
// Whole sentences for the live feed. The cut depends only on the words before
// it, so a growing draft never regroups what is already on the screen.
export function sentencesOf(text,limit=170){
  const rows=[],words=[]
  const flush=()=>{const s=words.splice(0).join(' ');if(/[\p{L}\p{N}]/u.test(s))rows.push(s)}
  for(const token of text.trim().split(/\s+/u)){
    const size=words.join(' ').length
    if(size>limit*1.5||size>limit&&breaks.has(normalize(token))&&!openEnds.has(normalize(words.at(-1))))flush()
    words.push(token)
    const end=token.toLowerCase().replace(/[»”’"')\]]+$/u,'')
    if(/[?!…]$/u.test(end)||end.endsWith('.')&&!shortForms.has(end)&&!/^\p{L}\.$/u.test(end)||size>limit&&/[,;:—]$/u.test(end))flush()
  }
  flush()
  return rows
}
// A partial result rewrites its last words several times a second. Show a word
// once two results in a row agree on it, and replace shown words at most once.
export class Steady{
  shown='';last='';held=0
  reset(text=''){this.shown=this.last=text;this.held=0;return text}
  take(text){
    text=text.replace(/\s*(?:…|\.{3})$/u,'')
    if(!text)return this.reset()
    // The beginning of a sentence appears at once.
    if(!this.shown)return this.reset(text)
    const a=this.last.split(' '),b=text.split(' ')
    let n=0
    while(n<a.length&&n<b.length&&normalize(a[n])===normalize(b[n]))n++
    this.last=text
    const count=this.shown?this.shown.split(' ').length:0
    if(n>=count||++this.held>3){this.held=0;this.shown=b.slice(0,Math.max(n,Math.min(count,b.length))).join(' ')}
    return this.shown
  }
  settle(){return this.reset(this.last)}
}
// One bubble holds one turn. A breath stays inside it, a real pause or a long
// monologue starts the next one. Times are seconds of the same recording.
export const TURN_PAUSE=2.5,TURN_SIZE=420
export const sameTurn=(end,start,size)=>Number.isFinite(end)&&Number.isFinite(start)&&start-end<TURN_PAUSE&&size<TURN_SIZE
// Store boundaries only. No second copy of a conversation in history.
export function captionRows(text,limit){
  const rows=splitLine(text,limit).map(text=>({text}))
  let start=0
  for(let i=0;i<rows.length;i++){
    const last=rows[i].text.split(' ').at(-1).toLowerCase().replace(/[»”’"')\]]+$/u,'')
    const period=last.endsWith('.')&&!shortForms.has(last)&&!/^\p{L}\.$/u.test(last)
    if(i+1===rows.length||period||/[?!…;]$/u.test(last)||/^[¿¡]/u.test(rows[i+1].text)){
      if(i>start)for(let j=start;j<=i;j++)rows[j].part=[j-start,i+1-start]
      start=i+1
    }
  }
  return rows
}
export function sentenceAt(rows,i){
  const row=rows[i],single=row.role==='me'&&row.spoken||row.text
  if(!Array.isArray(row.part))return {whole:single,last:true}
  const [offset,count]=row.part,start=i-offset
  if(!Number.isInteger(offset)||!Number.isInteger(count)||offset<0||offset>=count||start<0||start+count>rows.length)return {whole:single,last:true}
  const parts=rows.slice(start,start+count)
  if(!parts.every((r,j)=>r.part?.[0]===j&&r.part[1]===count))return {whole:single,last:true}
  return {whole:parts.map(r=>r.role==='me'&&r.spoken||r.text).join(' '),last:offset+1===count}
}
export function suggestion(source){
  const raw=source.trim().split(/\s+/), w=raw.map(normalize)
  if(w.length<2||w.includes('y')||/[,;:«»"]/.test(source))return
  const plural=['nosotros','nosotras'].includes(w[0]), subject=plural||w[0]==='yo'
  let pos=subject?1:0
  if(w[pos]==='no')pos++
  const form=w[pos], tail=w.slice(pos+1)
  if(!form||raw.slice(0,pos).some(x=>!/[\p{L}]$/u.test(x)))return
  function lesson(topic,right,note,transfer,answer){
    const sub=s=>raw.map((x,i)=>i===pos?x.replace(/\p{L}+/u,s):x).join(' ')
    return {topic,source,correction:sub(/^[A-ZÁÉÍÓÚ]/.test(raw[pos])?right[0].toUpperCase()+right.slice(1):right),note,questions:[[sub('___'),right],[transfer,answer]]}
  }
  if(!plural&&['soy','estoy'].includes(form)){
    if(tail.length===2&&tail[1]==='años'&&/^\d{1,3}$/.test(tail[0])&&+tail[0]>0&&+tail[0]<=120)return lesson('Возраст с tener','tengo','Возраст выражают глаголом tener. Для yo нужна форма tengo.','Mi hermana ___ veinte años. (tener)','tiene')
    if(tail.length===1&&['hambre','miedo','sed','sueño'].includes(tail[0]))return lesson('Состояния с tener','tengo','Для голода, жажды, страха и сонливости используют tener.','Nosotros ___ hambre. (tener)','tenemos')
  }
  if(!subject)return
  const rules=[
    ['saber','sé','sabemos','sabe sabes sabés saben','Ella ___ la respuesta.','sabe'],
    ['tener','tengo','tenemos','tiene tienes tenés tienen','Ella ___ tiempo.','tiene'],
    ['ser','soy','somos','es eres sos son','Ellas ___ de Chile.','son'],
    ['estar','estoy','estamos','está estás están','Ana ___ en casa.','está'],
    ['ir','voy','vamos','vas va van','Nosotras ___ al centro.','vamos'],
    ['hacer','hago','hacemos','haces hacés hace hacen','Yo ___ la cena.','hago'],
    ['querer','quiero','queremos','quieres querés quiere quieren','Mis amigos ___ ir al cine.','quieren'],
    ['poder','puedo','podemos','puedes podés puede pueden','Ella ___ venir el martes.','puede'],
    ['decir','digo','decimos','dices decís dice dicen','Yo siempre ___ la verdad.','digo'],
    ['venir','vengo','venimos','vienes venís viene vienen','Ella ___ de Córdoba.','viene'],
    ['hablar','hablo','hablamos','hablas hablás habla hablan','Ellos ___ español.','hablan'],
    ['vivir','vivo','vivimos','vives vivís vive viven','Ella ___ en Rosario.','vive']
  ]
  for(const [verb,yo,nos,forms,prompt,answer] of rules){
    const right=plural?nos:yo
    if(form!==right&&[verb,yo,nos,...forms.split(' ')].includes(form))
      return lesson(verb+' · настоящее время',right,'Согласуй глагол с подлежащим. Сравни yo '+yo+' и nosotros '+nos+'.',prompt+' ('+verb+')',answer)
  }
}
export function gradeWord(item,grade,now=Date.now()){
  if(item.due>now)return
  const interval=item.interval||0
  const days={again:0,difficult:1,remember:Math.max(2,interval*2),easy:Math.max(5,interval*3)}[grade]
  if(!Number.isFinite(days))throw Error('Некорректная оценка')
  item.interval=Math.min(180,days)
  item.last=now
  item.level=grade==='again'?1:grade==='difficult'?2:Math.max(3,item.level)
  item.scheduled=true
  item.attempts=(item.attempts||0)+1
  item.due=now+(days?item.interval*86400000:600000)
}
export function review(item,ok,now=Date.now()){
  if((item.due||0)>now)return
  item.streak=ok?Math.min(4,(item.streak||0)+1):0
  item.due=now+(ok?[0,1,3,7,14][item.streak]*86400000:600000)
  item.attempts=(item.attempts||0)+1
}
export function mark(db,chat,index,role,text){
  if(!chat||chat.movie||!chat.rows[index])throw Error('Реплика недоступна')
  const row=chat.rows[index]
  const spoken=role==='me'?text.trim():''
  if(role==='me'&&!spoken)throw Error('Проверь текст')
  if(row.spoken!==spoken||role!=='me') db.lessons=db.lessons.filter(l=>l.row!==row.id)
  // Explicit uncertainty must also outrank a delayed speaker prediction.
  if(role==='unknown'){delete row.voice;row.pinned=true}
  Object.assign(row,{role,spoken})
}
export {removeChat} from './storage.js'
// Study files: version 1 is Spanish only; version 2 gives each entry a language.
export const languageCode=/^[a-z]{2,3}(?:[_-][A-Za-z0-9]{2,8})*$/
export function entryLanguage(file,x){
  const code=file.version===2?(x?.language??file.sourceLanguage??'es'):'es'
  return typeof code==='string'&&languageCode.test(code)?code:null
}
export function importWords(db,file){
  const v2=file?.version===2
  if(!Array.isArray(file?.entries)||file.entries.length>20000||file.translationLanguage!=='ru'||(!v2&&(file.sourceLanguage??'es')!=='es'))throw Error('Нужен JSON словаря Habla с переводом на русский')
  const keys=new Set(db.words.map(w=>(w.lang||'es')+'|'+w.key))
  let added=0
  for(const x of file.entries){
    if(typeof x?.word!=='string'||typeof x?.translation!=='string'||x.word.length>120||x.translation.length>600)continue
    const key=normalize(x.word), lang=entryLanguage(file,x)
    if(!key||!lang||keys.has(lang+'|'+key)||!x.translation.trim())continue
    keys.add(lang+'|'+key)
    const knowledge=levels.indexOf(x.practice?.knowledge)
    const p=x.practice||{}
    const count=value=>Number.isSafeInteger(value)&&value>=0?value:0
    db.words.push({key,lang,lemma:typeof x.lemma==='string'?x.lemma:key,meaning:x.translation.trim(),favorite:x.favorite===true,level:Math.max(0,knowledge),due:Date.parse(p.due)||0,
      scheduled:p.scheduled!==false,attempts:count(p.attempts),interval:Math.min(180,count(p.interval)),
      hits:count(x.lookups),last:Date.parse(p.last)||0})
    added++
  }
  return added
}
export function endpoint(value){
  const url=new URL(value)
  if(url.username||url.password||url.search||url.hash||!(url.protocol==='https:'||(url.protocol==='http:'&&['localhost','127.0.0.1','[::1]'].includes(url.hostname))))throw Error('Укажи HTTPS-адрес без ключей и параметров')
  return url.href
}
export function parseLesson(text,source){
  const formatError=()=>Error('ИИ не вернул задание в нужном формате')
  let data
  try{data=JSON.parse(text.trim().replace(/^```(?:json)?\s*|\s*```$/g,''))}catch{throw formatError()}
  if(!data||typeof data!=='object'||Array.isArray(data))throw formatError()
  if(data.correct===true)return null
  if(!['topic','correction','note','prompt','answer'].every(k=>typeof data[k]==='string'&&data[k].trim()&&data[k].length<=800)||data.prompt.split('___').length!==2||data.prompt.includes('____')||
    ![data.correction,data.answer,data.prompt].every(x=>/\p{L}/u.test(x))||normalize(data.correction)===normalize(source))throw formatError()
  return {source,topic:data.topic,correction:data.correction,note:data.note,questions:[[source,data.correction],[data.prompt,data.answer]],ai:true}
}
export async function ask(config,key,messages,signal){
  const headers={'Content-Type':'application/json'}
  if(key)headers.Authorization='Bearer '+key
  const r=await fetch(endpoint(config.url),{method:'POST',credentials:'omit',cache:'no-store',redirect:'error',headers,signal,
    body:JSON.stringify({model:config.model,messages,stream:false})})
  if(!r.ok)throw Error('Ответ сервера ИИ · '+r.status)
  const content=(await r.json()).choices?.[0]?.message?.content
  if(typeof content!=='string'||!content.trim())throw Error('Ожидался ответ Chat Completions')
  return content.slice(0,8000)
}

// Prefer a short, varied set. Scheduled reviews precede brand-new material.
// A free practice round never advances or postpones a due review.
export function daily(db,now=Date.now()){
  const eligible=x=>!x.due||x.due<=now
  const earlier=(a,b)=>(a.due||Infinity)-(b.due||Infinity)
  const lessons=db.lessons.filter(eligible).sort(earlier)
  const words=db.words.filter(w=>w.scheduled!==false&&eligible(w)).sort(earlier)
  const items=[]
  for(let i=0;i<Math.max(lessons.length,words.length);i++){
    if(lessons[i])items.push(lessons[i])
    if(words[i])items.push(words[i])
  }
  return items
}
export function answerFeedback(typed,expected){
  if(normalize(typed)===normalize(expected))return 'Верно'
  if(fold(typed)===fold(expected))return 'Проверь знак ударения или диерезис'
  return 'Сравни с ответом'
}
export function recallFeedback(value,item,reverse){
 const clean=s=>normalize(s).replace(/ё/g,'е')
 const reply=clean(value)
 if(!reply)return 'Ответ пропущен'
 if(reverse)return answerFeedback(reply,item.key)
 return [item.meaning,...item.meaning.split(/[;·]/)].some(s=>clean(s)===reply)?'Верно':'Сравни с переводом'
}
export function wordResults(list,query,favorites,subset,order,locale='es'){
 const terms=fold(query).replace(/ё/g,'е').split(' ').filter(Boolean)
 const result=list.filter(w=>{
   if(favorites&&!w.favorite)return false
   if(subset==='Мой словарик'&&w.scheduled===false&&!w.favorite)return false
   if(subset==='Просмотренные'&&(w.scheduled!==false||w.favorite))return false
   if(subset==='Выражения'&&!w.key.includes(' '))return false
   if(subset==='Ещё учу'&&w.level>=3)return false
   if(subset==='Уже знаю'&&w.level<3)return false
   if(!terms.length)return true
   const text=fold([w.key,w.lemma||'',w.meaning].join(' ')).replace(/ё/g,'е')
   return terms.every(t=>text.includes(t))
 })
 if(order==='По алфавиту'){
   let collator
   try{collator=new Intl.Collator(locale.replace('_','-'))}catch{collator=new Intl.Collator()}
   result.sort((a,b)=>collator.compare(a.key,b.key))
 }
 if(order==='Частые')result.sort((a,b)=>(b.hits||0)-(a.hits||0))
 return result
}
