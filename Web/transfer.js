import {languageCode,levels,normalize,importWords,id,entryLanguage} from './model.js'

const iso=ms=>ms?new Date(ms).toISOString().replace(/\.\d{3}Z$/,'Z'):undefined
const signature=l=>JSON.stringify([l.lang||'es',normalize(l.source),normalize(l.correction),l.topic,l.note,l.questions])
const valid=(s,n)=>typeof s==='string'&&s.length<=n&&!!normalize(s)
const count=n=>Number.isSafeInteger(n)&&n>=0&&n<=1000000
const invalid=()=>{throw Error('Проверь формат файла занятий Habla')}
function checkWord(file,w){
    if(!valid(w?.word,120)||!valid(w.translation,600)||!entryLanguage(file,w))invalid()
    if(w.lemma!=null&&(typeof w.lemma!=='string'||w.lemma.length>200))invalid()
    if(w.lookups!=null&&!count(w.lookups))invalid()
    if(w.practice){
      const p=w.practice
      if(!levels.includes(p.knowledge)||typeof p.scheduled!=='boolean'||
         (p.attempts!=null&&!count(p.attempts))||(p.interval!=null&&(!count(p.interval)||p.interval>180)))invalid()
      for(const d of [p.due,p.last])if(d!=null&&(typeof d!=='string'||!Number.isFinite(Date.parse(d))))invalid()
    }
}
function checkLesson(file,l){
    if(l?.role!=='me'||!valid(l.source,500)||!valid(l.topic,800)||!valid(l.correction,800)||
        normalize(l.source)===normalize(l.correction)||typeof l.note!=='string'||l.note.length>800||
        (l.attempts!=null&&!count(l.attempts))||!count(l.streak)||l.streak>4||!Array.isArray(l.questions)||![1,2].includes(l.questions.length)||
        !l.questions.every(q=>Array.isArray(q)&&q.length===2&&q.every(s=>valid(s,800)))||
        (l.due!=null&&(typeof l.due!=='string'||!Number.isFinite(Date.parse(l.due))))||!entryLanguage(file,l))invalid()
}
export function studyFile(db,words,grammar,report=()=>{}){
  // Version 2: every entry and lesson names its language. Readers accept 1 and 2.
  const file={version:2,translationLanguage:'ru',entries:[]}
  let skipped=0
  if(words)for(const w of db.words){
    try{
      const entry={
        language:w.lang||'es',word:w.key,lemma:w.lemma||w.key,translation:w.meaning,favorite:!!w.favorite,lookups:w.hits||0,
        practice:{knowledge:levels[w.level],scheduled:w.scheduled!==false,due:iso(w.due),
          interval:w.interval||0,attempts:w.attempts||0,last:iso(w.last)}
      }
      checkWord(file,entry)
      file.entries.push(entry)
    }catch{skipped++}
  }
  if(grammar){
    const allowed=new Map()
    for(const c of db.chats)if(!c.movie)for(const r of c.rows)if(r.role==='me')allowed.set(r.id,[c.id,r.spoken])
    file.lessons=[]
    for(const l of db.lessons){
      const owner=allowed.get(l.row)
      if(l.chat==null&&l.row==null?l.confirmed!==true:!owner||owner[0]!==l.chat||owner[1]!==l.source)continue
      try{
        const lesson={language:l.lang||'es',role:'me',source:l.source,topic:l.topic,correction:l.correction,note:l.note,
          questions:l.questions,due:iso(l.due),streak:l.streak||0,attempts:l.attempts||0}
        checkLesson(file,lesson)
        file.lessons.push(lesson)
      }catch{skipped++}
    }
  }
  const message='Пропущено записей с некорректными данными: '+skipped+'.'
  if(skipped&&!file.entries.length&&!file.lessons?.length)throw Error(message)
  if(!file.entries.length&&!file.lessons?.length)throw Error('В выбранных разделах пока нет материала.')
  const json=JSON.stringify(file)
  if(new Blob([json]).size>5000000)throw Error('Файл больше 5 МБ. Выгрузи слова и задания отдельно.')
  previewStudy({words:[],lessons:[]},file)
  if(skipped)report(message)
  return json
}
export function previewStudy(db,file){
  if(!file||![1,2].includes(file.version)||file.translationLanguage!=='ru'||(file.version===1&&(file.sourceLanguage??'es')!=='es')||!Array.isArray(file.entries)||file.entries.length>20000||
     (file.lessons!==undefined&&(!Array.isArray(file.lessons)||file.lessons.length>2000)))invalid()
  if(file.sourceLanguage!=null&&(typeof file.sourceLanguage!=='string'||!languageCode.test(file.sourceLanguage)))invalid()
  for(const w of file.entries)checkWord(file,w)
  const snapshot={words:db.words.slice()}
  importWords(snapshot,file)
  const words=snapshot.words.slice(db.words.length)
  const lessons=[],seen=new Set(db.lessons.map(signature))
  for(const l of file.lessons||[]){
    checkLesson(file,l)
    const lang=entryLanguage(file,l)
    if(seen.has(signature({...l,lang})))continue
    seen.add(signature({...l,lang}))
    lessons.push({lang,topic:l.topic,source:l.source,correction:l.correction,note:l.note,questions:l.questions,
      streak:l.streak,attempts:l.attempts||0,due:Date.parse(l.due)||0})
  }
  return {words,lessons}
}
export function withStudy(db,added){
  const chats=[],lessons=[]
  for(const l of added.lessons){
    const row={id:id(),text:l.source,role:'me',spoken:l.source}
    const c={id:id(),date:Date.now(),movie:false,studyPhrase:true,lang:l.lang||'es',rows:[row]}
    chats.push(c)
    lessons.push({...l,id:id(),row:row.id,chat:c.id})
  }
  return {...db,words:[...added.words,...db.words],chats:[...chats,...db.chats],lessons:[...lessons,...db.lessons]}
}
