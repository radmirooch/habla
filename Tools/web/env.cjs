// Shared settings for the Chrome checks. HABLA_URL selects the server
// (default http://127.0.0.1:8765/), HABLA_SHOTS the screenshot folder.
const path=require('node:path'),fs=require('node:fs')
const URL=(process.env.HABLA_URL||'http://127.0.0.1:8765/').replace(/\/?$/,'/')
const ORIGIN=new globalThis.URL(URL).origin
const SHOTS=process.env.HABLA_SHOTS||process.env.HABLA_OUT||'.build'
fs.mkdirSync(SHOTS,{recursive:true})
const shotPath=name=>path.join(SHOTS,name+'.png')
// Stored learning data (IndexedDB, schema 2), after pending writes finish.
const state=page=>page.evaluate(async()=>(await import('./storage.js')).peek())
module.exports={URL,ORIGIN,SHOTS,shotPath,state}
