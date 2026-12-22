// Photograph every screen with sample data, in one theme, for a look by eye.
// node Tools/web/tour.cjs light|dark [folder]. Also checks that every text has
// a contrast of at least 4.5 and no button label is cut off.
const {chromium}=require('playwright')
const fs=require('node:fs'),path=require('node:path')
const env=require('./env.cjs')
const theme=process.argv[2]||'light',out=process.argv[3]||path.join(env.SHOTS,'tour-'+theme)
const width=Number(process.env.HABLA_WIDTH||390)
fs.mkdirSync(out,{recursive:true})
function inspect(){
 const root=document.querySelector('dialog[open]')||document.body,bad=[]
 const ctx=Object.assign(document.createElement('canvas'),{width:1,height:1}).getContext('2d',{willReadFrequently:true})
 const paint=list=>{ctx.clearRect(0,0,1,1);for(const c of list){ctx.fillStyle=c;ctx.fillRect(0,0,1,1)}return [...ctx.getImageData(0,0,1,1).data].slice(0,3)}
 const lum=rgb=>rgb.map(v=>(v/=255)<=.03928?v/12.92:((v+.055)/1.055)**2.4).reduce((a,v,i)=>a+v*[.2126,.7152,.0722][i],0)
 for(const el of root.querySelectorAll('*')){
  if(![...el.childNodes].some(n=>n.nodeType===3&&n.data.trim())||el.closest('[disabled],option,script,[aria-hidden=true],.hidden,noscript'))continue
  if(root===document.body&&el.closest('dialog'))continue
  const r=el.getBoundingClientRect(),st=getComputedStyle(el);if(!r.width||!r.height||st.visibility==='hidden')continue
  const layers=[];for(let n=el;n;n=n.parentElement)layers.unshift(getComputedStyle(n).backgroundColor)
  const back=lum(paint(layers)),front=lum(paint([...layers,st.color]))
  const ratio=(Math.max(back,front)+.05)/(Math.min(back,front)+.05)
  if(ratio<4.5)bad.push(ratio.toFixed(1)+' '+el.className+' «'+el.textContent.trim().slice(0,30)+'»')
  if(el.scrollWidth>el.clientWidth+1&&st.overflowX==='hidden'&&el.clientWidth)bad.push('cut «'+el.textContent.trim().slice(0,40)+'»')
 }
 return bad
}
;(async()=>{
 const b=await chromium.launch({channel:'chrome',headless:true})
 try{
  const ctx=await b.newContext({viewport:{width,height:844},deviceScaleFactor:1.5,isMobile:true,hasTouch:true,colorScheme:process.env.HABLA_SYSTEM||theme,locale:'ru-RU'})
  const p=await ctx.newPage();p.setDefaultTimeout(15000)
  const errors=[],weak=new Set();p.on('pageerror',e=>errors.push(e.message))
  await p.goto(env.URL);await p.waitForSelector('.welcome')
  await p.evaluate(async theme=>{
    const s=await import('./storage.js'),d=s.empty(),now=Date.UTC(2026,11,19,9,30),day=864e5
    const say=(text,role='unknown',more={})=>({id:crypto.randomUUID(),text,role,...more})
    d.theme=theme
    d.words=[['darse cuenta','осознать, понять',1,true,true],['despacio','медленно',0,true,false],['quedar','договориться о встрече; оставаться',2,true,false],['barrio','район, квартал',0,false,false],['estuviera','был бы (сослагательное)',1,false,false],['tener razón','быть правым',3,true,true]]
      .map(([key,meaning,level,scheduled,favorite],i)=>({key,meaning,level,scheduled,favorite,lang:'es',lemma:key,due:i%2?now+day:0,hits:i+1,queried:now-i*day}))
    const talk={id:'a',date:now,lang:'es',movie:false,rows:[say('Entonces nos encontramos mañana a las ocho, ¿te parece bien?','other'),say('Yo no sabe dónde está.','me',{spoken:'Yo no sabe dónde está.'}),say('Sí, claro.'),say('Me di cuenta de que tenías razón.'),say('Yo no sabe nada de eso.','unknown',{voice:0}),say('Mañana te llamo.','unknown',{voice:0})]}
    d.chats=[talk,{id:'b',date:now-day,lang:'es',movie:true,rows:[say('¿Qué estás haciendo acá a esta hora?'),say('No me digas que te olvidaste.')]}]
    d.lessons=[{id:'l',row:talk.rows[1].id,chat:'a',lang:'es',topic:'Спряжение глаголов',source:'Yo no sabe dónde está.',correction:'Yo no sé dónde está.',note:'С «yo» глагол saber даёт форму sé.',questions:[['Yo no ___ dónde está.','sé'],['Yo no sabe nada.','Yo no sé nada.']],due:0,attempts:2,streak:0}]
    await s.save(d)
  },theme)
  await p.reload();await p.waitForFunction(()=>document.querySelector('.controls .primary:not([disabled])'))
  let n=0
  const act=(a,v)=>p.locator('[data-a="'+a+'"]'+(v==null?'':'[data-v="'+v+'"]')+':visible').last().click()
  const shot=async(name,tall)=>{
    if(tall)await p.setViewportSize({width,height:tall})
    await p.waitForTimeout(180)
    for(const x of await p.evaluate(inspect))weak.add(name+' · '+x)
    await p.screenshot({path:path.join(out,String(++n).padStart(2,'0')+'-'+name+'.png')})
    if(tall)await p.setViewportSize({width,height:844})
  }
  const close=async()=>{if(await p.locator('dialog[open]').count())await p.evaluate(()=>document.querySelector('#sheet').close());await p.waitForTimeout(60)}
  const sheet=async(name,tall,...path)=>{for(const x of path)await act(...[].concat(x));await shot(name,tall);await close()}
  await shot('home')
  await sheet('languages',0,'languages');await sheet('phrases',0,'say');await sheet('manual',0,'manual')
  await sheet('captions',0,'font');await sheet('settings',0,'settings');await sheet('settings-all',1500,'settings');await sheet('models',2100,'settings','packs')
  await sheet('assistant',0,'settings','configure');await sheet('speakers',0,'settings','voicePanel')
  await sheet('transfer',0,'settings','transfer')
  await act('demo');await p.waitForTimeout(5200);await shot('dialog')
  const word=p.locator('#feed .speech button').nth(1);await word.click();await shot('word')
  if(await p.locator('[data-a=chooseEnd]').count()){await act('chooseEnd');await shot('range')}
  await close();await act('stop');await p.waitForTimeout(100)
  await act('cinema');await shot('cinema-home');await act('demo');await p.waitForTimeout(5200);await shot('cinema')
  await p.locator('#feed .speech button').nth(1).click();await shot('cinema-word');await close();await act('stop');await act('talk')
  await act('history');await shot('history');await act('openHistory','a');await shot('conversation',1100)
  await p.locator('[data-a=editRow]').nth(1).click();await shot('author');await act('suggest');await shot('correction');await close()
  // Replies recognised as mine: nothing is graded before the person confirms.
  await act('myRows');await p.locator('#mine input').nth(1).uncheck();await shot('mine');await act('confirmMine');await shot('mine-found')
  const roles=(await env.state(p)).chats[0].rows.slice(-2).map(x=>[x.role,x.voice]);if(JSON.stringify(roles)!=='[["me",0],["unknown",null]]')throw Error('roles '+JSON.stringify(roles))
  await act('myFix');if(!(await p.locator('#panel').innerText()).includes('Yo no sé nada de eso.'))throw Error('No correction');await close()
  await act('words');await shot('words');await p.locator('#wordsList [data-a=lookup]').first().click();await shot('word-edit');await close();await sheet('word-new',0,'newWord')
  await act('study');await shot('practice');await act('tab','Правила');await shot('rules');await act('tab','Прогресс');await shot('progress')
  await act('tab','Сегодня');await sheet('cards',0,'cardOptions');await act('practice');await shot('exercise');await act('reveal');await shot('answer')
  await act('endPractice')
  errors.push(...weak);if(errors.length)throw Error(errors.join('\n'))
  // One sheet per theme, easy to compare.
  const files=fs.readdirSync(out).filter(f=>/^\d/.test(f)).sort()
  const page=await b.newPage({viewport:{width:1500,height:900}})
  for(let i=0;i<files.length;i+=6){
    const html=files.slice(i,i+6).map(f=>'<figure><img src="data:image/png;base64,'+fs.readFileSync(path.join(out,f)).toString('base64')+'"><figcaption>'+f+'</figcaption></figure>').join('')
    await page.setContent('<style>body{margin:8px;display:flex;gap:8px;align-items:flex-start;background:#888;font:13px sans-serif}figure{margin:0;flex:1}img{width:100%}</style>'+html)
    await page.screenshot({path:path.join(out,'sheet'+(i/6+1)+'.png'),fullPage:true})
  }
  console.log('Saved',files.length,'screens ·',theme,'·',out)
 }finally{await b.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
