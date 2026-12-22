// Shared phone and Mac reader. All file, dictionary and persistence operations
// go through the host. Book strings are escaped even when loaded from disk.
;(() => {
 const base=new URL('.',document.currentScript.src)
 const h=s=>String(s).replace(/[&<>"']/g,c=>'&#'+c.charCodeAt(0)+';')
 const paths={
 plus:'M5 12H19M12 5V19',x:'M6 6L18 18M6 18L18 6',check:'M4 12L10 18L20 6',
 'chevron-right':'M9 5L16 12L9 19','chevron-left':'M15 5L8 12L15 19','arrow-right':'M3 12H21M14 5L21 12L14 19',
 bookmark:'M6 3H18V21L12 17L6 21Z',
 'messages-square':'M4 3H15Q17 3 17 5V12Q17 14 15 14H8L3 18V5Q3 3 4 3M20 8H21V21L17 18H11',
 'book-open':'M12 6Q8 3 2 4V19Q7 18 12 21Q17 18 22 19V4Q16 3 12 6V21',
 'book-marked':'M5 19V5Q5 3 7 3H19V21H7A2 2 0 0 1 7 17H19M10 3V11L13 9L16 11V3',
 layers:'M2 7L12 2L22 7L12 12ZM2 12L12 17L22 12M2 17L12 22L22 17',
 'library-big':'M4 4V20M8 4V20M12 4V20M16 4L21 20',highlighter:'M5 15L16 4L21 9L10 20ZM4 21L7 18M13 21H21',
 languages:'M2 5H14M8 2V5M12 5Q10 14 3 17M5 9L11 15M12 21L17 9L22 21M14 17H20',
 'file-up':'M6 21H3V3H14L21 10V21H18M14 3V10H21M12 22V13M8 17L12 13L16 17',
 clipboard:'M8 5H4V21H20V5H16M8 3H16V7H8ZM8 12H16M8 16H14',
 sparkles:'M10 4Q10 12 2 13Q10 14 10 22Q11 14 19 13Q11 12 10 4ZM19 2V8M16 5H22',
 signal:'M3 19V16M8 19V13M13 19V9M18 19V5',
 wifi:'M2 8Q12 0 22 8M6 12Q12 7 18 12M9 16Q12 13 15 16M12 19V20',
 'battery-full':'M2 6H20V18H2ZM23 10V14M5 9H17V15H5ZM5 12H17'
 }
 const icon=n=>`<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${paths[n]}"/></svg>`
 const btn=(key,txt,cl='',v='',label='')=>`<button type="button" data-do="${key}" value="${v}" class="${cl}" ${label?'aria-label="'+label+'"':''}>${txt}</button>`
 const rep=(n,f)=>Array.from({length:n},(_,i)=>f(i)).join('')
 function art(i){
 const city=`<rect width="200" height="300" fill="#fac88f"/><circle cx="137" cy="161" r="41" fill="#fff0b8"/>
 <path fill="#d36b4d" d="M0 196L18 184V149H48V181H75V169H95V214H170V182H200V300H0Z"/>
 <path fill="#a44236" d="M0 120L61 156V300H0ZM180 183L200 179V300H176Z"/>
 <path fill="#502e43" d="M0 139L45 160V300H0ZM54 215L78 193L107 211V300H54ZM119 224V190H124L130 168L135 190H140V227Z"/>
 ${rep(3,k=>rep(3,j=>`<path d="M${6+k*14} ${160+j*35+k*5}l7 3v17l-7 -2z" fill="${(k+j)%2?'#f8aa69':'#ae5241'}"/>`))}
 <path d="M0 289L115 216L200 240V300H0" fill="#ffb35e"/><path d="M0 300L115 216L33 300M200 298L130 217L177 300" fill="#a94532"/>
 <path stroke="#36263c" fill="none" stroke-width="2" d="M-5 124Q113 204 210 113M-5 125Q115 217 207 141M51 155V270M42 171L62 178M170 169V267M85 245L117 213L146 243"/>
 <path fill="#183948" d="M150 300L174 198L154 120L178 175L200 112L183 202L169 300Z"/>
 ${rep(29,j=>`<circle cx="${198-Math.abs(Math.sin(j*2.44))*47}" cy="${86+(j*23)%90}" r="${10+j%9}" fill="${['#254950','#173e47','#356056','#163945'][j%4]}"/>`)}
 <path fill="#243348" d="M0 293L82 243L40 285L87 272L58 295L151 284L180 250L200 246V300H0Z"/>
 <g transform="translate(100 223)"><circle cy="-6" r="4" fill="#2a2132"/><path fill="#2a2132" d="M-5 0L4 -2L7 20L3 19L2 34H0L-1 20L-5 33H-8L-5 18H-9Z"/></g>`
 const sea=`<rect width="200" height="300" fill="#153b60"/><circle cx="62" cy="173" r="37" fill="#f2d182"/>
 <path d="M120 166L0 147L0 179Z" fill="#fff3b4" opacity=".6"/><path d="M108 254L117 164H134L145 254Z" fill="#fff0cf"/><path d="M112 207H140L138 194H114ZM108 236H143L142 224H109ZM113 159L126 145L138 159Z" fill="#dc6147"/>
 <path stroke="#ecce80" stroke-width="4" d="M119 159V168H132V159Z"/>
 <path fill="#101f38" d="M0 270L95 241L144 228L177 243L200 224V300H0Z"/>
 ${rep(7,j=>`<path d="M0 ${221+14*j}q30 -15 60 0t60 0t85 0" stroke="${j%2?'#66a4ad':'#427c92'}" stroke-width="4" fill="none"/>`)}`
 const lemon=`<rect width="200" height="300" fill="#f8eac0"/><path d="M-5 304Q93 183 205 129" stroke="#356040" stroke-width="5" fill="none"/>
 ${rep(9,j=>`<g transform="translate(${26+(j*57)%160} ${154+j*16}) rotate(${j%2?38:-48})"><path fill="${j%2?'#29513a':'#619158'}" d="M0 0Q-42 -20 0 -57Q33 -20 0 0"/><path stroke="#fcdd8b" d="M0 0V-42"/></g>`)}
 ${rep(3,j=>`<g transform="translate(${45+j*56} ${190+(j%2)*54}) rotate(31)"><path fill="#f4ae17" d="M0 -39Q7 -30 14 -30C45 -20 33 25 7 31L0 39L-9 30C-43 13 -32 -24 -9 -31Z"/><ellipse rx="20" ry="28" cx="-6" cy="-2" fill="#ffd346"/><path d="M-21 -1Q-21 -15 -12 -19" stroke="#fff0a8" stroke-width="4" fill="none"/></g>`)}`
 const train=`<rect width="200" height="300" fill="#a7362e"/><path d="M32 300V195A68 68 0 0 1 168 195V300" fill="#f3b072"/><circle cx="114" cy="182" r="27" fill="#ffdf95"/><path fill="#69302c" d="M29 230L87 186L133 212L177 196V280H28Z"/><path fill="#2b2530" d="M0 245L73 215V205H115V240L200 230V300H0Z"/><path d="M10 300L88 231M176 300L104 231" stroke="#f7b169" stroke-width="4"/><circle cx="95" cy="214" r="4" fill="#ffe58e"/><path d="M0 300L95 237L200 300" fill="#ab392c"/>`
 const island=`<rect width="200" height="300" fill="#92cec6"/><circle cx="93" cy="172" r="45" fill="#fff1c4"/><path d="M0 225L62 178L98 196L162 152L200 170V300H0" fill="#1c6867"/><path d="M0 254L82 205L146 221L200 202V300H0" fill="#103e52"/><path d="M0 279Q43 229 120 250T200 240V300H0" fill="#f5ce91"/><path d="M0 292Q85 248 142 273T200 250V300H0" fill="#329796"/>`
 return `<svg class="art" aria-hidden="true" viewBox="0 0 200 300" preserveAspectRatio="xMidYMax slice">${[city,sea,lemon,train,island][i]}</svg>`
 }
 const track=p=>`<div class="track"><div style="width:${p}%"></div></div>`
 const palette=['#4f2632','#ffe7b9','#254832','#fff0cb','#0c4046']
 Object.assign(paths,{download:'M12 3V15M7 10L12 15L17 10M4 15V20H20V15',search:'M17 10A7 7 0 1 1 3 10A7 7 0 1 1 17 10M15 15L21 21',globe:'M22 12A10 10 0 1 1 2 12A10 10 0 1 1 22 12M2 12H22M12 2Q3 12 12 22Q21 12 12 2',repeat:'M3 12A9 9 0 1 0 6 5L3 8M3 3V8H8',folder:'M2 6V19H22V7H10L8 4H2Z'})
 const bookArt=i=>{
 if(i<5)return art(i)
 const inks=[['#f3d6a2','#9a3926','#252c36'],['#163e45','#ad8f55','#ecdbb2'],['#3a4362','#899db7','#f8ded0'],['#773626','#dc9155','#ffedbc'],['#c7d6c3','#4f7872','#133635'],['#422445','#be7876','#f7d6a9'],['#233f77','#6b9fbd','#f3ddb0'],['#e5cf9b','#757336','#353825'],['#28505a','#ce6653','#ffdfb6']][i-5]
 const [bg,mid,fg]=inks
 const motif=i===5?`<g stroke="${fg}" fill="${fg}"><path d="M81 255L91 173H109L119 255ZM84 173L100 153L116 173Z"/>${rep(4,j=>`<path transform="rotate(${j*90+28} 100 177)" d="M100 177V112H110V161H100" fill="${fg}"/>`)}</g>`:i===7?rep(7,j=>`<path d="M-5 ${130+18*j}Q100 ${60+j*24} 210 ${148+21*j}" fill="none" stroke="${j%2?fg:mid}" stroke-width="9"/>`):i===12?rep(6,j=>`<ellipse cx="100" cy="184" rx="23" ry="73" transform="rotate(${j*30} 100 184)" stroke="${fg}" fill="none" stroke-width="2"/>`):`<circle cx="100" cy="176" r="51" fill="${mid}"/><path d="M30 278V193Q100 95 170 193V278M53 278V198Q100 123 147 198V278M73 278V201Q100 160 127 201V278" fill="none" stroke="${fg}" stroke-width="6"/>`
 return `<svg class="art" viewBox="0 0 200 300" aria-hidden="true"><path fill="${bg}" d="M0 0H200V300H0Z"/><rect x="12" y="11" width="176" height="278" fill="none" stroke="${fg}"/>${motif}<path fill="${mid}" d="M0 256Q80 212 200 251V300H0Z"/><path fill="${fg}" d="M0 257Q60 287 200 246V300H0Z"/></svg>`
 }

 const ink=palette.concat(['#252c36','#ecdbb2','#f8ded0','#ffedbc','#133635','#f7d6a9','#6ba5ac','#353825','#ffdfb6'])
 const cover=b=>`<span class="cover" style="color:${ink[b.art]}">${bookArt(b.art)}<strong>${h(b.title)}</strong></span>`
 const catalog=window.hablaCatalog
 const percent=b=>Math.round((b.page+1)*100/b.count)
 const source=b=>b.size?'GITenberg · GitHub · '+Math.ceil(b.size/1000)+' КБ':'Рассказ · '+b.level
 const local=id=>'meta-'+id

 window.mountBooks=async (host,api)=>{
   const root=host.attachShadow({mode:'open'})
   root.innerHTML=`<link rel="stylesheet" href="${base}books.css"><div id="view"></div><div role="status" hidden></div>
     <input type="file" hidden accept=".epub,.txt,application/epub+zip,text/plain">`
   const $=s=>root.querySelector(s), view=$('#view'), notice=$('[role=status]'), picker=$('[type=file]')
   const lang=api.lang
   let mine=[],book,pages,tab='mine',query='',busy=false,selected,words=[],places=[],timer
   const find=id=>mine.find(b=>b.id===id)
   const available=()=>mine.filter(b=>b.lang===lang).sort((a,b)=>b.time-a.time)
   function say(message) {
     clearTimeout(timer)
     notice.textContent=message
     notice.hidden=false
     timer=setTimeout(()=>notice.hidden=true,4500)
   }
   async function run(fn) {
     if(busy)return
     busy=true
     try { await fn() }
     catch(e) {
       say(e?.name==='QuotaExceededError'?'Недостаточно места для книги.':e?.message||'Не удалось сохранить. Проверь свободное место.')
     }
     finally { busy=false; view.removeAttribute('inert') }
   }
   async function save(next) {
     await api.put(local(next.id),next)
     const old=find(next.id)
     if(old) Object.assign(old,next)
     else mine.push(next)
   }
   function list() {
     const recent=available()[0], own=tab==='mine'
     const matches=(own?available():catalog).filter(b=>(b.title+' '+b.author+' '+(b.level||'')).toLowerCase().includes(query.toLowerCase().trim()))
     const more=own&&recent&&!query
     $('#results').innerHTML=(more?`<button class="continue" data-do="open" value="${recent.id}">
       ${cover(recent)}<span><small>ПРОДОЛЖИТЬ ЧТЕНИЕ</small><b>${h(recent.title)}</b>${h(recent.author)}
       ${track(percent(recent))}Стр. ${recent.page+1} из ${recent.count}</span>${icon('chevron-right')}</button>`:'')+
       (own&&!recent&&!query?`<div class="empty">${cover(catalog[0])}<div><h2>Что почитаем?</h2>Добавь свой EPUB без защиты или TXT в UTF-8 до 32 МБ. Книги останутся на устройстве.
        ${lang==='es'?btn('catalog','Выбрать в каталоге','primary'):''}</div></div>`:'')+
       (!own?'<p>Испанский · '+catalog.length+' произведения. Скачай один раз и читай без сети.</p>':'')+
       (matches.length?`<h2>${own?'На полке':'В каталоге'} · ${matches.length}</h2><div class="grid">`+matches.map(b=>{
         const saved=find(b.id)
         return `<div class="tile">
           <button data-do="${saved?'open':'download'}" value="${b.id}">${cover(b)}<b>${h(b.title)}</b>
           <span>${h(b.author)}</span><span>${saved?'На устройстве · '+percent(saved)+'%':source(b)}</span>
           ${saved?'':'<strong>'+icon('download')+' Скачать</strong>'}</button>
           ${saved?btn('details','•••','more',b.id,'Управление книгой'):''}</div>`
       }).join('')+'</div>':query?'<p>Совпадений нет</p>':'')
   }
   function shelf() {
     book=pages=selected=null
     view.className=''
     view.innerHTML=`<section><div class="bar"><h1>Библиотека</h1>${btn('import',icon('plus')+' Свой файл','add')}</div>
       <div class="tabs">${btn('mine','Мои книги',tab==='mine'?'active':'')}${btn('catalog','Каталог',tab==='catalog'?'active':'')}</div>
       <label>${icon('search')}<input type="search" aria-label="Поиск" placeholder="Название, автор или уровень" value="${h(query)}"></label>
       <div id="results"></div></section>`
     $('input[type=search]').oninput=e=>{query=e.target.value;list()}
     list()
     view.scrollTop=0
   }
   async function add(file,item,era=api.era?.()) {
     const data=await window.readBook(file,item?.encoding)
     if(data.language && data.language!==lang) throw Error('Язык EPUB — '+data.language+'. Выбери его в Habla перед импортом.')
     const id=item?.id||crypto.randomUUID()
     const next={id,lang,title:item?.title||data.title,author:item?.author||data.author,
       art:item?.art??mine.length%5,page:0,count:data.pages.length,marks:[],time:Date.now()}
     if(era!==api.era?.())throw Error('Библиотека очищена, книга не добавлена.')
     if(api.insert){
       await api.insert(next,data.pages)
       mine.push(next)
     }else{
       await api.put('text-'+id,data.pages)
       try{await save(next)}
       catch(e){await api.remove('text-'+id).catch(()=>{});throw e}
     }
     tab='mine';query=''
     open(next,data.pages)
   }
   async function download(item) {
     const era=api.era?.()
     view.inert=true
     say('Загрузка…')
     let file
     try {
       if(!item.url&&api.story) file=new File([await api.story(item.id)],item.id+'.txt')
       else {
         const res=await fetch(item.url||new URL(item.id+'.txt',base),{
           credentials:'omit',referrerPolicy:'no-referrer',redirect:'error',signal:AbortSignal.timeout(60000)})
         if(!res.ok) throw Error()
         file=new File([await res.blob()],item.id+'.txt')
         if(item.size && file.size!==item.size)throw Error()
       }
     } catch { throw Error('Не удалось скачать книгу. Проверь сеть или попробуй позже.') }
     notice.hidden=true
     await add(file,item,era)
   }
   function open(b,data) {
     if(!data?.length) throw Error('Текст недоступен. Добавь книгу заново.')
     book=b;pages=data;draw()
   }
   // Per device, across books. Only accept known options from storage.
   const defaults={theme:'auto',font:'system',size:21,spacing:'normal',margin:'normal',highlight:true}
   const fonts={
     system:['Системный','-apple-system, BlinkMacSystemFont, system-ui, sans-serif'],
     georgia:['Georgia','Georgia, serif'],
     palatino:['Palatino','Palatino, "Palatino Linotype", serif'],
     avenir:['Avenir','Avenir, "Avenir Next", system-ui, sans-serif']
   }
   const themes={auto:'Авто',light:'Белая',paper:'Бумага',night:'Ночь'}
   const spacing={tight:1.35,normal:1.6,loose:1.9}
   const margins={tight:'clamp(12px, 3vw, 24px)',normal:'clamp(20px, 5vw, 48px)',loose:'clamp(32px, 9vw, 86px)'}
   let prefs={...defaults}
   async function loadPrefs(){
     const saved=await api.get('reader') || {size:await api.get('size')}
     for(const [key,choices] of Object.entries({theme:themes,font:fonts,spacing,margin:margins})){
       if(Object.hasOwn(choices,saved[key]))prefs[key]=saved[key]
     }
     if(Number.isInteger(saved.size))prefs.size=Math.max(16,Math.min(36,saved.size))
     if(typeof saved.highlight==='boolean')prefs.highlight=saved.highlight
   }
   function applyPrefs(){
     // Keep the first fully visible word in place as line wrapping changes.
     const top=$('.tools').getBoundingClientRect().bottom
     const anchor=view.scrollTop>0 && Array.from(root.querySelectorAll('.word')).find(w=>w.getBoundingClientRect().top>=top)
     const before=anchor && anchor.getBoundingClientRect().top
     view.dataset.theme=prefs.theme
     view.classList.toggle('plain',!prefs.highlight)
     const style=$('article').style
     style.fontFamily=fonts[prefs.font][1]
     style.fontSize=prefs.size+'px'
     style.lineHeight=spacing[prefs.spacing]
     style.paddingInline=margins[prefs.margin]
     if(anchor)view.scrollTop+=anchor.getBoundingClientRect().top-before
   }
   function stylePanel(){
     const choices=(key,values)=>Object.entries(values).map(([id,name])=>
       `<button data-pref="${key}" value="${id}">${name}</button>`).join('')
     const panel=$('#appearance')
     panel.innerHTML=`<div class="bar"><b>Вид текста</b>${btn('done','Готово')}</div>
       <div class="themes" role="group" aria-label="Тема чтения">${choices('theme',themes)}</div>
       <label>Шрифт<select id="face">${Object.entries(fonts).map(([id,[name]])=>`<option value="${id}">${name}</option>`).join('')}</select></label>
       <div class="bar">Размер<div class="stepper">
         <button data-pref="size" value="-1" aria-label="Мельче">А−</button><output></output>
         <button data-pref="size" value="1" aria-label="Крупнее">А+</button></div></div>
       <div class="bar">Интервал<div class="stepper" role="group" aria-label="Межстрочный интервал">
         ${choices('spacing',{tight:'1,35',normal:'1,6',loose:'1,9'})}</div></div>
       <div class="bar">Поля<div class="stepper" role="group" aria-label="Поля">
         ${choices('margin',{tight:'Узкие',normal:'Средние',loose:'Шире'})}</div></div>
       <label>Подсветка слов<input type="checkbox" id="highlight"></label>
       <button data-pref="reset">Вернуть исходный вид</button>`
     $('#face').onchange=e=>changePref('font',e.target.value)
     $('#highlight').onchange=e=>changePref('highlight',e.target.checked)
     syncPanel()
   }
   function syncPanel(){
     $('#face').value=prefs.font
     $('#face').style.fontFamily=fonts[prefs.font][1]
     $('#highlight').checked=prefs.highlight
     $('#appearance output').textContent=prefs.size
     for(const el of root.querySelectorAll('#appearance [data-pref]')){
       const key=el.dataset.pref
       if(key==='size')el.disabled=Number(el.value)<0?prefs.size<=16:prefs.size>=36
       else if(key!=='reset')el.setAttribute('aria-pressed',String(prefs[key]===el.value))
     }
   }
   function changePref(key,value){
     if(key==='reset')prefs={...defaults}
     else if(key==='size')prefs.size+=Number(value)
     else prefs[key]=value
     applyPrefs()
     syncPanel()
     api.put('reader',{...prefs}).catch(()=>say('Не удалось сохранить вид текста на устройстве.'))
   }
   function showPanel(show){
     const panel=$('#appearance')
     if(!panel)return
     const trigger=$('[data-do=type]')
     if(show){
       close()
       $('#options').hidden=true
       stylePanel()
     }
     panel.hidden=!show
     trigger.setAttribute('aria-expanded',String(show))
     if(show){
       panel.scrollTop=0
       $('[data-do=done]').focus({preventScroll:true})
     }
   }
   function draw() {
     selected=null; words=[]; places=[]
     const i=book.page, marked=book.marks.includes(i)
     const body=pages[i].trim().split('\n').map((line,n)=>'<p'+(!n&&(!i||/^(cap[ií]tulo|chapter|capitolo|parte|libro)\s/i.test(line))?' class="chapter"':'')+'>'+line.split(/([\p{L}\p{M}]+(?:['’\-][\p{L}\p{M}]+)*)/gu).map((w,j,all)=>{
        if(j%2===0)return h(w)
        const n=words.push(w)-1
        places.push([all,j])
        return `<span role="button" tabindex="0" data-do="word" data-index="${n}" class="word">${w}</span>`
     }).join('')+'</p>').join('')
     view.className='reading'
     view.innerHTML=`<div class="bar tools">${btn('mine',icon('chevron-left')+' Книги')}<b>${h(book.title)}</b>
       ${btn('type','Aa','','','Вид текста')+btn('mark',icon('bookmark'),marked?'filled':'','',marked?'Снять закладку':'Поставить закладку')}</div>
       <div id="appearance" role="region" aria-label="Вид текста" hidden></div><div id="options" hidden></div><div class="spread"><article>${body}</article>
       <aside hidden></aside></div>
       <footer>${btn('prev',icon('chevron-left'),'','','Назад')+btn('jump',`${i+1} / ${book.count} ▾`)+btn('next',icon('chevron-right'),'','','Вперёд')}</footer>`
     view.scrollTop=0
     applyPrefs()
     $('[data-do=prev]').disabled=!i
     $('[data-do=next]').disabled=i===book.count-1
   }
   async function move(page) {
     if(!Number.isInteger(page)||page<0||page>=book.count)return
     await save({...book,page,time:Date.now()});draw()
   }
   function close() {
     if(selected)selected.el.textContent=words[selected.el.dataset.index]
     $('article').style.paddingBottom=''
     $('aside').hidden=true
     for(const w of root.querySelectorAll('.chosen'))w.classList.remove('chosen')
     selected=null
   }
   async function lookup(el,end=el) {
     const start=Math.min(+el.dataset.index,+end.dataset.index)
     const stop=Math.max(+el.dataset.index,+end.dataset.index)
     // Numbers between the words belong to the phrase: «tiene 15 años».
     const [line,from]=places[start],[same,to]=places[stop]
     const parts=line===same?line.slice(from,to+1).flatMap((x,i)=>i%2?x.match(/\p{N}+(?:[.,:]\p{N}+)*/gu)||[]:[x]):words.slice(start,stop+1)
     const key=parts.join(' ').replaceAll('’',"'").toLowerCase().normalize('NFC')
     if(key.length>120)return say('Выбери фразу до 120 символов.')
     const {meaning,scheduled,lemma}=await api.lookup(key)
     close();selected={key,meaning,el,end}
     const tokens=root.querySelectorAll('.word')
     for(let n=start;n<=stop;n++)tokens[n].classList.add('chosen')
     const card=$('aside')
     card.hidden=false
     card.innerHTML=`<div class="bar"><h2>${h(key)}</h2>${btn('close',icon('x'),'','','Закрыть')}</div>
       ${lemma && lemma!==key?'<small>Начальная форма · '+h(lemma)+'</small>':''}
       ${meaning?'<p>'+h(meaning)+'</p>':'<p id="fallback">Ищу перевод на устройстве…</p><textarea rows="2" maxlength="600" aria-label="Значение" placeholder="Свой перевод"></textarea>'}
       <div class="actions">${scheduled?'<b>✓ В словарике</b>':btn('save','В словарик','primary')}
       ${meaning&&el===end?btn('quiz','Закрепить'):''}
       ${el===end?btn('selectPhrase','Перевести фразу'):''}</div>`
     if(!meaning)fillMissing(selected)
     reveal(card,end)
   }
   async function fillMissing(request){
     const note=$('#fallback'), input=$('aside textarea')
     let result
     try{result=await api.fallback(request.key)}catch{}
     if(selected!==request||!note.isConnected)return
     if(input.value){note.hidden=true;return}
     const value=result?.translation||result?.definition
     if(value){
       input.value=value
       note.textContent=result.translation?'Машинный перевод · проверь значение':'Перевод из словаря'
     }else{
       note.textContent=result?.hint||'Не удалось перевести. Введи свой вариант.'
       if(result?.packs&&api.packs)note.insertAdjacentHTML('beforeend',btn('packs','Модели и словари'))
     }
     reveal($('aside'),request.end)
   }
   function reveal(card,el){
     if(card.getBoundingClientRect().top<el.getBoundingClientRect().bottom && getComputedStyle(card).position==='absolute'){
       $('article').style.paddingBottom=card.offsetHeight+'px'
       el.scrollIntoView({block:'center'})
     }
   }
   async function action(el) {
     const v=el.value, opt=$('#options')
     if(el.dataset.do!=='type' && book && !$('#appearance').hidden)showPanel(false)
     switch(el.dataset.do){
       case 'mine': tab='mine';query='';shelf();break
       case 'catalog':
         if(lang!=='es')return say('Сейчас каталог на испанском. Выбери испанский в Habla.')
         tab='catalog';query='';shelf();break
       case 'import': picker.click();break
       case 'download': await download(catalog.find(b=>b.id===v));break
       case 'details': {
         const parent=el.parentNode
         parent.innerHTML=`<b>${h(find(v).title)}</b><p>Удалить книгу и закладки с устройства? Слова останутся.</p>${btn('cancel','Отмена')+btn('remove','Удалить','',v)}`
         break
       }
       case 'cancel':list();break
       case 'remove':
         await api.remove('text-'+v);await api.remove(local(v))
         mine=mine.filter(b=>b.id!==v);list();break
       case 'open': {
         const b=find(v), data=await api.get('text-'+v)
         if(!data)throw Error('Книга удалена. Обнови библиотеку.')
         await save({...b,time:Date.now()});open(b,data);break
       }
       case 'type':showPanel($('#appearance').hidden);break
       case 'done':$('[data-do=type]').focus({preventScroll:true});break
       case 'jump': {
         if(!opt.hidden){opt.hidden=true;break}
         opt.hidden=false
         opt.innerHTML=`<input type="number" min="1" max="${book.count}" value="${book.page+1}" aria-label="Страница">${btn('go','Перейти')}
             ${book.marks.length?'Закладки '+book.marks.map(n=>btn('go',n+1,'',n+1)).join(''):''}`
         break
       }
       case 'mark': {
         const marks=book.marks.includes(book.page)?book.marks.filter(i=>i!==book.page):[...book.marks,book.page].sort((a,b)=>a-b)
         await save({...book,marks})
         el.classList.toggle('filled',marks.includes(book.page))
         el.ariaLabel=marks.includes(book.page)?'Снять закладку':'Поставить закладку'
         opt.hidden=true;break
       }
       case 'go':await move(Number(v||opt.querySelector('input').value)-1);break
       case 'prev':await move(book.page-1);break
       case 'next':await move(book.page+1);break
       case 'packs':api.packs();break
       case 'selectPhrase':
         selected={...selected,choosing:true}
         $('article').style.paddingBottom=''
         $('aside').innerHTML='<div class="bar">Нажми последнее слово фразы'+btn('close',icon('x'),'','','Отмена')+'</div>'
         break
       case 'word':
         if(selected?.choosing)await lookup(selected.el,el)
         else await lookup(el)
         break
       case 'close':close();break
       case 'save': {
         const meaning=selected.meaning||$('aside textarea').value.trim()
         if(!meaning)return say('Введи перевод.')
         await api.word(selected.key,meaning)
         await lookup(selected.el,selected.end);break
       }
       case 'quiz':
         selected.el.textContent='_____'
         $('aside').innerHTML=`<p>${h(selected.meaning)}</p><input placeholder="Вспомни слово" autocomplete="off" autocapitalize="none">
          ${btn('answer','Проверить')+btn('show','Показать')}`
         $('aside input').focus();break
       case 'answer':
         if($('aside input').value.trim().toLowerCase().normalize('NFC')!==selected.key)return say('Попробуй ещё раз')
         say('Верно!')
         // fall through
       case 'show':await lookup(selected.el);break
     }
   }
   root.addEventListener('click',e=>{
     const el=e.target.closest('button,.word')
     if(el?.dataset.pref)changePref(el.dataset.pref,el.value)
     else if(el)run(()=>action(el))
     else if(!e.target.closest('#appearance'))showPanel(false)
   })
   root.addEventListener('keydown',e=>{
     if(!book)return
     if(e.target.matches('.word') && (e.key==='Enter'||e.key===' ')){
       e.preventDefault()
       e.target.click()
       return
     }
     if(e.key==='Escape' && !$('#appearance').hidden){
       showPanel(false)
       $('[data-do=type]').focus({preventScroll:true})
       return
     }
     if(e.target.closest('#appearance,input,textarea,select'))return
     if(e.key==='ArrowRight'||e.key==='ArrowLeft')run(()=>move(book.page+(e.key==='ArrowRight'?1:-1)))
   })
   picker.onchange=()=>{
     const file=picker.files[0];picker.value=''
     if(file)run(()=>add(file))
   }
   await run(async()=>{
     mine=await api.list()
     await loadPrefs()
     shelf()
   })
 }
})()
