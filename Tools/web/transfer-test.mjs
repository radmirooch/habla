import {empty,mark,removeChat,gradeWord,suggestion} from '../../Web/model.js'
import {previewStudy,withStudy,studyFile} from '../../Web/transfer.js'
import {readFileSync,writeFileSync} from 'node:fs'
import assert from 'node:assert/strict'
import {join} from 'node:path'
const out=process.env.HABLA_OUT||'.build'
const fromMac=JSON.parse(readFileSync(join(out,'mac-transfer.json')))
const snapshot=empty()
const preview=previewStudy(snapshot,fromMac)
assert.equal(snapshot.words.length,0)
const db=withStudy(snapshot,preview)
assert.equal(db.words[0].key,'prueba')
assert.equal(db.lessons[0].source,'Yo no sabe.')
assert.equal(db.chats[0].rows[0].role,'me')
assert.equal(db.chats[0].studyPhrase,true)
assert.deepEqual(previewStudy(db,fromMac),{words:[],lessons:[]})
const other={id:'x',movie:true,rows:[{id:'y',role:'me',text:'private',spoken:'private'}]}
db.chats.push(other)
db.lessons.push({...db.lessons[0],row:'y',chat:'x',source:'private'})
db.ai={url:'https://ai.private.test',model:'private'}
gradeWord(db.words[0],'easy',1730053300123)
db.lessons[0].due=1730053300123
db.lessons[0].streak=3
const json=studyFile(db,true,true)
writeFileSync(process.env.HABLA_TRANSFER_OUT||join(out,'phone-transfer.json'),json)
assert.equal(JSON.parse(json).version,2)
assert(JSON.parse(json).entries.every(e=>e.language==='es')&&JSON.parse(json).lessons.every(l=>l.language==='es'))
assert(!json.includes('private'))
assert(!studyFile(db,true,false).includes('Yo no'))
assert.equal(JSON.parse(studyFile(db,false,true)).entries.length,0)
assert.equal(JSON.parse(json).entries[0].practice.interval,5)
assert.equal(JSON.parse(json).lessons[0].due,'2024-10-27T18:21:40Z')
for(const bad of [{role:'other'},{role:'unknown'},{questions:[[]]},{due:'bad'},{streak:5},{source:''},{topic:42}]){
 const f=JSON.parse(json);Object.assign(f.lessons[0],bad)
 assert.throws(()=>previewStudy(empty(),f))
}
const imported=withStudy(empty(),previewStudy(empty(),JSON.parse(json)))
mark(imported,imported.chats[0],0,'other','')
assert.equal(imported.lessons.length,0)
removeChat(imported,imported.chats[0])
assert.equal(imported.chats.length,0)
assert.equal(imported.words.length,1)
assert.equal(suggestion('Yo no puede ir.').correction,'Yo no puedo ir.')
console.log('PASS · native → web → JSON, progress, privacy, malformed and foreign lessons, deletion')

const {snapshot:sessionSnapshot}=await import('../../Web/storage.js')
const retained=withStudy(empty(),previewStudy(empty(),JSON.parse(json)))
retained.chats[0].rows.push({id:'private',role:'other',text:'private'})
retained.retention='session'
const disk=sessionSnapshot(retained)
assert(!JSON.stringify(disk).includes('private'))
assert.equal(disk.chats.length,0)
assert.equal(retained.chats[0].rows.length,2)
assert.equal(studyFile(disk,true,true),json)
removeChat(retained,retained.chats[0])
assert.equal(retained.lessons[0].chat,undefined)
assert.equal(retained.lessons[0].row,undefined)
assert.equal(studyFile(retained,true,true),json)
console.log('PASS · session snapshot and manual deletion retain only the approved exercise')
{
 const one=JSON.parse(json).lessons[0],file={version:2,translationLanguage:'ru',entries:[],lessons:[{...one,attempts:3,streak:0},{...one,note:'Своя заметка'}]}
 const db=withStudy(empty(),previewStudy(empty(),file))
 assert.deepEqual(db.lessons.map(l=>l.attempts),[3,one.attempts||0]);assert.equal(previewStudy(db,file).lessons.length,0)
 console.log('PASS · two exercises of one phrase, attempts travel')
}
