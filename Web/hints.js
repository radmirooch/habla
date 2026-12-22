// Small translations under the words. The source text is laid out first and
// alone: a hint takes the free space under its word and never moves a word.
const quiet={
 es:'a al ante con contra de del desde e el en entre hacia hasta la las le les lo los me mi mis ni no o os para pero por que se si sin sobre su sus te tu tus u un una unas unos y ya yo tú vos él ella nos es son ha he han hay muy más como sí',
 en:"a an the and or but of to in on at by for from with as if so that this it its i you he she we they me him her us them my your his our their is are was were be been am do does did don't not no yes have has had will would can could i'm it's",
 it:"a ad al allo alla ai agli alle da dal dalla di del dello della dei degli delle e ed il lo la i gli le in nel nella con su sul per tra fra un uno una che chi non no sì si mi ti ci vi ne o ma se io tu lui lei noi voi loro è sono ho hai ha hanno più come mio tuo suo",
 pt:'a ao aos as à às com da das de do dos e é em na nas no nos num numa o os ou para pela pelo por que se sem seu sua te um uma uns umas me mi eu tu ele ela nós vocês você não sim já mais muito mas meu minha são está foi tem como'}
const sets=new Map()
// Articles, prepositions and pronouns: their one-word translations are noise.
export function isQuiet(key,lang){
 if(!sets.has(lang))sets.set(lang,new Set((quiet[lang]||'').split(' ')))
 return sets.get(lang).has(key)
}
// slots: words of one visual row that own a hint, {left,right,want}, sorted.
// Returns the left edge and width of each hint, or null when it does not fit.
// Dictionary marks («мед.», «устар.», «[1]») belong to the card, not to the hint.
export function plain(gloss){
 const text=gloss.replace(/\s*\[\d+\]/gu,'').replace(/^(?:[а-яё]{2,}\.,?\s+)+(?=\S{2})/u,'').trim()
 return text||gloss
}
export function fit(slots,width,gap=7){
 const out=slots.map(s=>{
   const w=Math.min(s.want,width),c=(s.left+s.right)/2
   return {left:Math.max(0,Math.min(width-w,c-w/2)),width:w}
 })
 const touches=i=>{const o=out[i],s=slots[i],c=(s.left+s.right)/2;return o.left<=c+1&&o.left+o.width>=c-1}
 for(let guard=slots.length+1;guard--;){
   const on=out.map((o,i)=>o?i:-1).filter(i=>i>=0)
   // Push right, then back left from the edge, always from the ideal position.
   for(const i of on){const s=slots[i],w=out[i].width;out[i].left=Math.max(0,Math.min(width-w,(s.left+s.right)/2-w/2))}
   for(let n=1;n<on.length;n++){const a=out[on[n-1]],b=out[on[n]],over=a.left+a.width+gap-b.left
     if(over>0){const back=Math.min(over/2,a.left-(n>1?out[on[n-2]].left+out[on[n-2]].width+gap:0));a.left-=Math.max(0,back);b.left=a.left+a.width+gap}}
   for(let n=on.length-1,edge=width;n>=0;n--){const o=out[on[n]];o.left=Math.min(o.left,edge-o.width);edge=o.left-gap}
   const bad=on.filter(i=>out[i].left<-.5||!touches(i))
   if(!bad.length)break
   // Drop the widest hint near the conflict. A tap on the word still shows it.
   const near=on.filter(i=>bad.some(b=>Math.abs(on.indexOf(b)-on.indexOf(i))<=1))
   out[near.reduce((a,b)=>out[b].width-(slots[b].right-slots[b].left)>out[a].width-(slots[a].right-slots[a].left)?b:a)]=null
 }
 return out
}
// Place the hints of one bubble. Reads first, writes after: one reflow.
export function place(text){
 if(!text)return
 const hints=[...text.querySelectorAll('small')]
 for(const w of text.querySelectorAll('.lift'))w.classList.remove('lift')
 text.style.minWidth=''
 if(!hints.length)return
 const box=text.getBoundingClientRect()
 if(!box.width)return
 // A short bubble may grow to the right for its hint, up to the feed width.
 const bubble=text.parentNode,feed=bubble.closest('#feed')
 const room=feed?Math.max(box.width,feed.clientWidth*(bubble.dataset.voice!=null?.92:1)-28):box.width
 let edge=0
 const rows=new Map()
 for(const el of hints){
   // A phrase can cross a line break: use its widest visible part.
   const parts=new Map()
   for(const w of el.closest('.token').querySelectorAll('.w')){
     const r=w.getBoundingClientRect(),y=Math.round(r.top-box.top),p=parts.get(y)
     if(p)p.right=r.right-box.left
     else parts.set(y,{left:r.left-box.left,right:r.right-box.left,word:w,y})
   }
   const slot=[...parts.values()].sort((a,b)=>(b.right-b.left)-(a.right-a.left)||a.y-b.y)[0]
   if(!slot)continue
   slot.el=el;slot.want=Math.ceil(el.offsetWidth)
   if(!rows.has(slot.y))rows.set(slot.y,[])
   rows.get(slot.y).push(slot)
 }
 const writes=[]
 for(const slots of rows.values()){
   slots.sort((a,b)=>a.left-b.left)
   const at=fit(slots,room)
   slots.forEach((s,i)=>{writes.push([s,at[i]]);if(at[i])edge=Math.max(edge,at[i].left+at[i].width)})
 }
 for(const [s,at] of writes){
   s.el.classList.toggle('off',!at)
   if(!at)continue
   s.word.classList.add('lift')
   if(s.el.parentNode!==s.word)s.el.remove(),s.word.append(s.el)
   s.el.style.left=(at.left-s.left)+'px'
 }
 if(edge>box.width)text.style.minWidth=Math.ceil(edge)+'px'
}
export const placeAll=root=>root?.querySelectorAll('.speech>.text').forEach(place)
