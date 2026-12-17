const speakerNames={me:'Я',one:'Собеседник 1',two:'Собеседник 2',unknown:'Не определён',pending:'Слушаю…',off:'Без автора'}
const identities=['one','me','two']
const edits=new Map()
const identifying=()=>$('#aiStudy').checked&&$('#ownVoice').checked
let editing=-1
function speakerFor(i,now){
 if(!identifying())return 'off'
 if(edits.has(i))return edits.get(i)
 const clip=clips[i]
 if(now<clip.t+clip.d+100)return 'pending'
 return i===5?'unknown':identities[clip.s]
}
function updateVoice(row,now,instant){
 const who=speakerFor(row.i,now)
 const el=row.el
 el.classList.toggle('flow',!instant)
 if(el.dataset.voice===who)return
 const free=box.clientWidth-row.width
 const x=who==='me'?free-18:['one','two'].includes(who)?18:free/2
 el.style.setProperty('--x',x+'px')
 el.dataset.voice=who
 row.label.textContent=speakerNames[who]
 row.label.disabled=who==='off'
 row.label.ariaLabel='Изменить автора · '+speakerNames[who]
}
function voiceSettings(){
 const on=identifying()
 $('.chathead small').textContent=on?'Три голоса · определение автора':'Три голоса · без определения автора'
 $('#speakerHint').textContent=on?'Ты справа. Собеседники слева, у каждого свой цвет. Нажми на подпись, чтобы исправить автора.':'Для распределения реплик включи оба переключателя.'
}
function pickRole(i){
 if(!identifying())return
 pause();editing=i
 const dialog=$('#roles')
 $('#whichLine').textContent=clips[i].b.map(b=>b[0]).join(' ')
 for(const button of dialog.querySelectorAll('[data-who]'))button.setAttribute('aria-pressed',button.dataset.who===speakerFor(i,time))
 dialog.showModal()
}
$('#roles').onclick=e=>{
 const b=e.target.closest('button')
 if(!b)return
 if(b.dataset.who){
   if(b.dataset.who==='auto')edits.delete(editing)
   else edits.set(editing,b.dataset.who)
   draw()
 }
 $('#roles').close()
}
for(const id of ['aiStudy','ownVoice'])$('#'+id).onchange=()=>{voiceSettings();draw()}
voiceSettings()
