// A local, scripted walkthrough. No input devices, external models or saved profile.
const samples=@SAMPLES@
const speech=$('#speech')
const tabs=[['Диалог','Кто это сказал?'],['Разбор','Правка и объяснение'],['Голос','Ударение и повтор'],['Практика','Беседа с ИИ'],['Моя база','Что повторить дальше']]
const seed=()=>({tab:0,role:'',actual:'',saved:false,answer:'',stress:'',practice:'',favorite:false,day:'0',recall:''})
let lesson=seed(),voice=null,playingKey='',voiceFrame=0
speech.innerHTML='<div class="intro"><div><h1>Моя речь</h1><p>Прототип будущих функций · пример разговора у кафе</p></div><button class="reset" data-act="resetAll">Начать заново</button></div><div class="reviewGrid"><nav id="steps" aria-label="После диалога"></nav><section id="review"></section></div><p class="bottomNote">Вымышленный диалог, синтетические голоса и готовые ответы. Демо не слушает микрофон, не отправляет данные и не меняет твою статистику.</p>'
function switchTab(tab){
 pause();stopSample()
 const learn=tab==='speech'
 $('.main').hidden=learn;speech.hidden=!learn
 if(learn){
   for(const b of document.querySelectorAll('#modes button')){
     b.classList.toggle('on',b.dataset.id===tab);b.setAttribute('aria-pressed',b.dataset.id===tab)
   }
   renderReview()
 }else{
   anchored=null;mode=tab;s=profiles[mode];options();layout()
 }
 if(location.hash!==(learn?'#speech':'#'+mode))location.hash=learn?'speech':mode
 scrollTo(0,0)
}
function byHash(){
 const tab=location.hash.slice(1)
 if(tab==='speech'&&speech.hidden)switchTab(tab)
 else if(['movie','dialog'].includes(tab)&&(!speech.hidden||mode!==tab))switchTab(tab)
 else if(!tab&&!speech.hidden)switchTab(mode)
}
window.addEventListener('hashchange',byHash)
const btn=(key,label,style='ghost',value='')=>'<button class="'+style+'" data-act="'+key+'" data-value="'+value+'">'+label+'</button>'
const nextStep=(n,t)=>btn('step',t,'primary',n)
const line=(text,style='hint')=>'<p class="'+style+'">'+text+'</p>'
const es=text=>'<div class="es" lang="es">'+text+'</div>'
const panel=(html,tint=false)=>'<div class="panel'+(tint?' tint':'')+'">'+html+'</div>'
const listen=(id,title='Послушать',slow=false)=>btn('listen',icon('<path d="M4 10h4l5-5v14l-5-5H4zM17 8q4 4 0 8m3-11q7 7 0 14"/>')+title,'say',id+(slow?'_slow':''))
let conversation=false
function stopSample(){
 conversation=false
 if(voice){voice.pause();voice.onended=null;voice=null}
 playingKey='';cancelAnimationFrame(voiceFrame)
 speech.querySelectorAll('.playing').forEach(b=>b.classList.remove('playing'))
}
function playSample(id,button){
 const same=playingKey===id
 stopSample()
 if(same)return
 const [key,slow]=id.split('_')
 playingKey=id
 const a=voice=new Audio('data:audio/wav;base64,'+samples[key].src)
 a.playbackRate=slow ? 0.72 : 1
 button.classList.add('playing')
 const bars=[...speech.querySelectorAll('.signal i')]
 function paint(){
   if(a!==voice)return
   if(key==='sample')bars.forEach((b,i)=>b.classList.toggle('past',i<bars.length*a.currentTime/a.duration))
   voiceFrame=requestAnimationFrame(paint)
 }
 a.onended=stopSample
 a.play().then(paint).catch(()=>{if(voice===a){stopSample();button.textContent='Не удалось воспроизвести'}})
}
function choices(key,items,cls=''){
 return '<div class="actions">'+items.map(([id,t])=>'<button class="'+cls+'" data-act="'+key+'" data-value="'+id+'" aria-pressed="'+(lesson[key]===id)+'">'+t+'</button>').join('')+'</div>'
}
const wrong='Yo no sabe dónde está el café.'
const right='Yo no sé dónde está el café.'
function turn(label,text,key,me=false,focus=false){
 return '<div class="turn'+(me?' mine':'')+(focus?' focus':'')+'"><div class="between"><strong>'+label+'</strong>'+listen(key,'Пример')+'</div>'+es(text)+'</div>'
}
async function previewConversation(){
 stopSample()
 conversation=true
 const review=$('#review')
 review.innerHTML='<div class="between"><h2>Во время разговора</h2>'+btn('finish','К разбору')+'</div>'+line('Звучит пример. Во время беседы просто читай. Свою реплику можно подтвердить позже.')+'<div id="stream"></div><div class="flex"><span class="mini" id="statusVoice">Говорит собеседник</span></div>'
 try{
   for(const [id,author,text] of [['ask','Собеседник','¿Vamos a tomar algo?'],['mine','Возможно, я','Yo no sé dónde está el café.'],['reply','Собеседник','Está al lado del parque.']]){
     if(!conversation)return
     const a=voice=new Audio('data:audio/wav;base64,'+samples[id].src)
     const msg=node('div','turn listening')
     const words=node('div','es')
     const tag=node('strong','','Слушаю…')
     msg.append(tag,words)
     $('#stream').append(msg)
     $('#statusVoice').textContent=identifying()?'Определяю голос…':'Без определения автора'
     const tokens=text.split(' ')
     const spans=tokens.map(w=>{const t=node('span','',w+' ');t.style.visibility='hidden';words.append(t);return t})
     await a.play()
     if(!conversation||voice!==a)return
     await new Promise(resolve=>{
       a.onended=resolve;a.onpause=resolve
       function paint(){
         if(voice!==a||!conversation){resolve();return}
         spans.forEach((t,i)=>t.style.visibility=i===0||a.currentTime/a.duration>=i/tokens.length?'visible':'hidden')
         if(!a.ended)voiceFrame=requestAnimationFrame(paint)
       }
       paint()
     })
     if(!conversation||voice!==a)return
     spans.forEach(t=>t.style.visibility='visible')
     if(identifying()){
       tag.textContent=author
       msg.classList.add(id==='mine'?'myVoice':'theirVoice')
       $('#statusVoice').textContent=id==='mine'?'Подтверди после разговора':'Собеседник'
     }else tag.textContent='Без автора'
     await new Promise(resolve=>setTimeout(resolve,300))
     if(voice!==a)return
   }
   $('#statusVoice').textContent='Диалог завершён'
   review.insertAdjacentHTML('beforeend',btn('finish','Проверить свою реплику','primary'))
 }catch{if(conversation){stopSample();renderReview()}}
}
function who(){
 const mine=lesson.role==='me'
 const first=lesson.actual==='wrong'?wrong:right
 let html='<div class="between"><h2>После разговора</h2>'+btn('live','▶ Весь диалог · 6 с','say')+'</div>'+
 line('Послушай вторую реплику. Распознавание могло исправить ошибку за говорящего.')+
 turn('Собеседник','¿Vamos a tomar algo?','ask')+
 turn(mine?'Я':lesson.role==='other'?'Собеседник':'Автор не подтверждён',first,'mine',true,true)+
 turn('Собеседник','Está al lado del parque.','reply')+
 panel('<h3>Чья вторая реплика?</h3>'+choices('role',[['me','Я'],['other','Собеседник'],['unknown','Не уверен']])+
 (mine?'<h3>Что ты действительно сказал?</h3>'+choices('actual',[['wrong','Yo no sabe…'],['right','Yo no sé…'],['unsure','Не помню']])+line('В примере голос произносит «sabe», а в исходной расшифровке стоит «sé». Подтверди услышанное.'):(lesson.role?line('Эту фразу пропускаем. В личный разбор попадает только подтверждённая собственная речь.') :line('Реплики из «Кино» и чужая речь не влияют на твой прогресс.'))),true)
 if(mine&&['wrong','right'].includes(lesson.actual))html+=nextStep(1,'Подтвердить и разобрать')
 return html
}
function grammar(){
 if(lesson.role!=='me'||!['wrong','right'].includes(lesson.actual))return '<h2>Чью речь разбираем?</h2>'+line('Сначала отметь свою реплику и проверь расшифровку. Неуверенные ответы пропускаем.')+nextStep(0,'К разговору')
 if(lesson.actual==='right')return '<h2>Фраза уже верна</h2>'+panel(es(right)+line('Yo sé — «я знаю». В этом примере исправлять нечего.'))+nextStep(2,'Потренировать произношение')
 const answer=lesson.answer
 return '<div class="between"><h2>Как сказать «я не знаю»</h2><span class="mini">Saber · настоящее время</span></div>'+
 panel(line('Как ты сказал')+es('Yo no <del>sabe</del> dónde está el café.')+'<hr>'+line('Возможная правка')+es('Yo no <span class="mark">sé</span> dónde está el café.')+line('Я не знаю, где находится кафе.')+'<div class="flex">'+listen('mine','До')+listen('fixed','После')+'</div>',true)+
 line('После <b>yo</b> нужен глагол в первом лице — <b>sé</b>. Форма <b>sabe</b> подходит к él, ella или usted.','accent')+
 panel('<h3>Примени правило</h3>'+es('Yo no ___ cómo llegar al centro.')+choices('answer',[['sabe','sabe'],['sé','sé'],['sabés','sabés']],'choice')+
 '<div aria-live="polite">'+(answer?answer==='sé'?line('Верно. Я не знаю, как добраться до центра.','good'):line(answer==='sabés'?'Sabés подходит к vos. Здесь говорит сам человек.':'Sabe подходит к él, ella или usted. Попробуй ещё раз.','wrong'):'')+'</div>')+
 (lesson.saved?line('Правило добавлено в «Мою базу».','good')+nextStep(2,'К произношению'):btn('save','Подтвердить правку и добавить в базу','primary'))
}
function pronunciation(){
 const v=lesson.stress
 return '<div class="between"><h2>Ударение в слове café</h2><span class="mini">Тренировка слуха</span></div>'+
 line('По расшифровке нельзя узнать, как прозвучало слово. В будущем можно будет отдельно включить микрофон и произнести только эту фразу.')+
 panel('<div class="signal" aria-hidden="true">'+samples.sample.bars.map(x=>'<i style="height:'+Math.max(6,x)+'%"></i>').join('')+'</div>'+
 '<div class="flex" style="justify-content:center">'+listen('sample','Образец')+listen('sample','Медленно',true)+listen('fixed','В контексте')+'</div>',true)+
 '<h3>На какой слог падает ударение?</h3>'+choices('stress',[['first','CA · fe'],['last','ca · FÉ']],'choice')+
 (v?panel('<div class="syllables">ca · <b>FÉ</b></div>'+line(v==='last'?'Верно. Ударный слог — fé.':'Послушай ещё раз. Ударение падает на последний слог.',v==='last'?'good':'wrong')+line('Повтори вслух «Yo no sé dónde está el café». Обрати внимание на последний слог.')):'')+
 line('Волна показывает звук образца. В демо проверяется только выбор слога, микрофон выключен.','hint')+
 '<details class="panel"><summary>Как будет выглядеть разбор голоса?</summary><div class="accent">'+line('Пример обратной связи · вымышленная попытка','mini')+es('CA-fe → ca-FÉ')+line('В этой попытке сильнее прозвучал первый слог. Выдели голосом fé и повтори слово целиком.')+'</div>'+line('Если голосов несколько или мешает шум, приложение предложит повторить фразу без оценки. Для упражнения понадобится отдельное согласие на микрофон. Весь диалог записывать не нужно.')+'</details>'+
 nextStep(3,'Попробовать в разговоре')
}
function practice(){
 const v=lesson.practice
 return '<div class="between"><h2>Новая ситуация</h2><span class="mini">ИИ · пример беседы</span></div>'+
 line('Теперь ты у музея. Попробуй ответить «Не знаю». Для примера подготовлены три ответа.')+
 turn('Собеседник','¿Sabés dónde está el museo?','other')+
 choices('practice',[['other','Yo no sabe.'],['correct','Yo no sé.'],['vos','Yo no sabés.']])+
 (v==='correct'?es('¡Muy bien!')+turn('Собеседник','Está en la esquina. ¿Vamos?','end')+line('Форма sé верна. В вопросе ты услышал sabés — в Аргентине это обычная форма с vos.','good')+
 btn('favorite',lesson.favorite?'Убрать «en la esquina» из базы':'＋ В базу · en la esquina — на углу'):
 v?panel(line(v==='vos'?'Собеседник обращается к тебе на vos. От своего лица начни с «yo».':'Sabe — «он или она знает». Скажи от своего лица.','wrong')+line('Попробуй ещё раз.')):'')+
 nextStep(4,'Посмотреть мою базу')
}
function library(){
 const r=lesson.recall
 return '<div class="between"><h2>Моя база</h2><span class="mini">Пример плана</span></div>'+
 line('Здесь видны только твои действия в демо. Смена дня показывает, как будет выглядеть следующее занятие.')+
 choices('day',[['0','Сегодня'],['1','Завтра']])+
 (lesson.saved?panel('<div class="between"><h3>Saber · первое лицо</h3>'+btn('remove','Удалить','reset')+'</div>'+
 (Number(lesson.day)===0?es(right)+line('Из подтверждённой фразы у кафе. Завтра попробуй применить правило без подсказки.'):
 es('Yo no ___ dónde está la estación.')+choices('recall',[['sabés','sabés'],['sabe','sabe'],['sé','sé']],'choice')+
 (r?line(r==='sé'?'Верно. В примере следующее повторение через 3 дня.':'Ещё раз через 10 минут. Подсказка — yo sé.',r==='sé'?'good':'wrong'):'')),true):
 panel('<h3>Пока нет подтверждённых правок</h3>'+line('Выбери «Я» → «Yo no sabe…» и подтверди исправление в разборе.')+nextStep(0,'К примеру разговора')))+
 (lesson.favorite?panel('<div class="between"><h3>Выражение из практики</h3>'+btn('favorite','Удалить','reset')+'</div>'+es('en la esquina')+line('на углу')):'')+
 panel('<h3>Что уже попробовал</h3>'+line((lesson.stress==='last'?'✓ Ударение определено на слух':'Ударение · можно потренироваться')+'<br>'+(lesson.practice==='correct'?'✓ Правильный ответ в диалоге':'Беседа · можно продолжить')+'<br>Произношение голоса не оценивалось.')+'<div class="flex">'+btn('step','Ударение','ghost',2)+btn('step','Беседа','ghost',3)+'</div>')
}
function renderReview(){
 $('#steps').innerHTML=tabs.map(([name,sub],i)=>btn('step','<i>'+(i+1)+'</i><span>'+name+'<small>'+sub+'</small></span>',i===lesson.tab?'now':'',i)).join('')
 $('#review').innerHTML=[who,grammar,pronunciation,practice,library][lesson.tab]()
}
speech.onclick=e=>{
 const b=e.target.closest('[data-act]');if(!b)return
 const {act,value}=b.dataset
 if(act==='live'){previewConversation();return}
 if(act==='listen'){playSample(value,b);return}
 stopSample()
 if(act==='finish'){renderReview();return}
 if(act==='resetAll')lesson=seed()
 else if(act==='step')lesson.tab=Number(value)
 else if(act==='role'||act==='actual'){
   if(lesson[act]===value)return
   if(act==='role')lesson.actual=''
   lesson[act]=value;lesson.saved=false;lesson.answer='';lesson.recall=''
 }else if(act==='save'){lesson.saved=true;lesson.tab=2}
 else if(act==='remove'){lesson.saved=false;lesson.recall=''}
 else if(act==='favorite')lesson.favorite=!lesson.favorite
 else lesson[act]=value
 renderReview()
 if(['step','resetAll','save'].includes(act))scrollTo(0,0)
}
byHash()
