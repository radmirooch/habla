// Read text only. Never render book markup, follow links or extract files to disk.
window.readBook = (() => {
  const limit = 32 * 1024 * 1024
  const utf8 = new TextDecoder('utf-8',{fatal:true})
  function check(ok,why='Не удалось прочесть EPUB. Проверь файл и защиту от копирования.') {
    if (!ok) throw Error(why)
  }

  // Central directory: EPUBs can use data descriptors instead of local sizes.
  function archive(bytes) {
    const view = new DataView(bytes.buffer,bytes.byteOffset,bytes.length)
    const u16 = p=>view.getUint16(p,true), u32 = p=>view.getUint32(p,true)
    let end = bytes.length-22
    while (end>=0 && end>=bytes.length-65557 && u32(end)!==0x06054b50) end--
    check(end>=0 && u32(end)===0x06054b50 && !u32(end+4) && u16(end+10)<=10000)
    let at = u32(end+16), remaining = limit
    const files = new Map()
    for (let i=0;i<u16(end+10);i++) {
      check(at+46<=end && u32(at)===0x02014b50)
      const n = u16(at+28)
      files.set(utf8.decode(bytes.subarray(at+46,at+46+n)),at)
      at+=46+n+u16(at+30)+u16(at+32)
    }
    return async path=>{
      const p = files.get(path)
      check(p!=null && !(u16(p+8)&1))
      const off=u32(p+42), method=u16(p+10), size=u32(p+24)
      check(u32(off)===0x04034b50 && (method===0||method===8))
      remaining-=size
      check(remaining>=0,'В EPUB больше 32 МБ текста.')
      const start=off+30+u16(off+26)+u16(off+28)
      check(start+u32(p+20)<=end)
      let data=bytes.subarray(start,start+u32(p+20))
      if (method===8) {
        const input=new Blob([data]).stream().pipeThrough(new DecompressionStream('deflate-raw')).getReader()
        data=new Uint8Array(size)
        let pos=0
        for (;;) {
          const {done,value}=await input.read()
          if (done) break
          if (pos+value.length>size) { await input.cancel(); check(false) }
          data.set(value,pos)
          pos+=value.length
        }
        check(pos===size)
      }
      check(data.length===size)
      const source=utf8.decode(data)
      check(!/<!ENTITY/i.test(source))
      const xml=new DOMParser().parseFromString(source.replace(/&nbsp;/g,' '),'application/xml')
      check(!xml.querySelector('parsererror'))
      return xml
    }
  }
  async function epub(data) {
    const xml=archive(data)
    const tags=(el,name)=>Array.from(el.getElementsByTagNameNS('*',name))
    const root=tags(await xml('META-INF/container.xml'),'rootfile')[0]
    const path=root.getAttribute('full-path'), packageDoc=await xml(path)
    const manifest=new Map(tags(packageDoc,'item').map(el=>[el.getAttribute('id'),el]))
    const sections=[]
    for (const ref of tags(packageDoc,'itemref')) {
      const item=manifest.get(ref.getAttribute('idref'))
      check(item)
      if (!/html/.test(item.getAttribute('media-type'))) continue
      const url=new URL(item.getAttribute('href'),new URL(path,'https://book.invalid/'))
      check(url.origin==='https://book.invalid')
      const doc=await xml(decodeURIComponent(url.pathname.slice(1)))
      const body=tags(doc,'body')[0]
      if (!body) continue
      for (const el of body.querySelectorAll('style,script,svg,iframe,object,template')) el.remove()
      for (const el of body.querySelectorAll('br,p,div,li,section,h1,h2,h3,h4,h5,h6,tr,blockquote')) {
        el.before('\n'); el.after('\n')
      }
      sections.push(body.textContent)
    }
    const field=name=>tags(packageDoc,name)[0]?.textContent.trim().slice(0,180)
    return {sections,title:field('title'),author:field('creator'),language:field('language')?.split('-')[0]}
  }
  function paginate(sections) {
    const pages=[]
    for (const section of sections) {
      // Keep real paragraph breaks, joining hard-wrapped lines of plain text.
      const clean=section.replace(/\r\n?/g,'\n').trim()
      const text=clean.includes('\n\n') ? clean.replace(/([^\n])\n(?=[^\n])/g,'$1 ') : clean
      let page=''
      for (const line of text.split(/\n+/)) {
        const s=line.trim()
        if (!s) continue
        if (/^(cap[ií]tulo|chapter|capitolo|parte|libro)\s/i.test(s) && s.length<120 && page) {
          pages.push(page); page=''
        }
        check(!/\S{4097}/u.test(s),'Слишком длинное слово. Проверь формат текста.')
        for (const word of s.split(/\s+/)) {
          if (page.length+word.length>900 && page) { pages.push(page); page='' }
          page+=(page && !page.endsWith('\n')?' ':'')+word
        }
        page+='\n'
      }
      if (page) pages.push(page)
    }
    check(pages.length,'В книге нет доступного текста.')
    return pages
  }
  return async (file,encoding='utf-8')=>{
    check(file.size<=limit,'Выбери файл до 32 МБ.')
    const data=new Uint8Array(await file.arrayBuffer())
    let book
    if (/\.epub$/i.test(file.name)) {
      try { book=await epub(data) }
      catch(e) { check(false,e.message.includes('32 МБ')?e.message:undefined) }
    } else {
      check(/\.txt$/i.test(file.name),'Поддерживаются EPUB и TXT.')
      let text
      try { text=new TextDecoder(encoding,{fatal:true}).decode(data) } catch { check(false,'Сохрани TXT в кодировке UTF-8.') }
      check(!text.includes('\0'),'Нужен текстовый файл UTF-8.')
      book={sections:[text]}
    }
    return {title:book.title||file.name.replace(/\.[^.]+$/,'').slice(0,180),author:book.author||'Свой файл',
      language:book.language,pages:paginate(book.sections)}
  }
})()
