// Offline word lookup coverage, not translation accuracy. Does not log the text.
// node Tools/coverage.mjs es file.txt [other.conllu ...]
import {readFileSync} from 'node:fs'
import {wordPair} from '../Web/packs.js'
const [lang,...paths]=process.argv.slice(2)
if(!['es','en','it','pt'].includes(lang)||!paths.length)throw Error('Use: node Tools/coverage.mjs es|en|it|pt file.txt [file.conllu ...]')
const dict=JSON.parse(readFileSync(new URL('../Data/dict/'+lang+'-ru.json',import.meta.url)))
const freq=new Map()
for(const path of paths){
 let text=readFileSync(path,'utf8')
 if(path.endsWith('.conllu')){
   // Use natural spelling (contractions included), not the annotated lemmas.
   text=text.split(/\r?\n/).filter(l=>l.startsWith('# text = ')).map(l=>l.slice(9)).join('\n')
   if(!text)throw Error('Missing # text records')
 }
 const tokens=text.toLowerCase().normalize('NFC').replaceAll('’',"'").match(/[\p{L}\p{M}]+(?:['\-][\p{L}\p{M}]+)*/gu)||[]
 for(const token of tokens)freq.set(token,(freq.get(token)||0)+1)
}
if(!freq.size)throw Error('No words')
let tokens=0,exact=0,parts=0,unique=0
for(const [word,n] of freq){
 tokens+=n
 if(Object.hasOwn(dict,word))exact+=n
 else if(wordPair(dict,lang,word))parts+=n
 else continue
 unique++
}
const pct=(a,b)=>+(100*a/b).toFixed(2)
console.log({lang,tokens,exact,parts,missing:tokens-exact-parts,exactPercent:pct(exact,tokens),
 lookupPercent:pct(exact+parts,tokens),uniqueWords:freq.size,uniqueLookupPercent:pct(unique,freq.size)})
