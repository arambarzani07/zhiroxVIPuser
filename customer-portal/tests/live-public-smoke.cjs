'use strict';
const assert=require('node:assert/strict');
const crypto=require('node:crypto');
const fs=require('node:fs');
const path=require('node:path');
const base='https://zhirox.com';
const config=JSON.parse(fs.readFileSync(path.resolve(__dirname,'../vercel.json'),'utf8'));
const expected=Object.fromEntries(config.headers.find(x=>x.source==='/(.*)').headers.map(x=>[x.key.toLowerCase(),x.value]));
const assets=['index.html','app.js','styles.css','portal-banking.css','manifest.webmanifest','manifest-bootstrap.js','sw.js','apple-touch-icon.png'];
(async()=>{
 for(const name of assets){
   const res=await fetch(base+'/'+name,{redirect:'error',signal:AbortSignal.timeout(20000)});
   assert.equal(res.status,200,name+' HTTP status');
   for(const key of ['cache-control','content-security-policy','x-frame-options','x-content-type-options','referrer-policy','strict-transport-security','permissions-policy','x-robots-tag']){
     assert.equal(res.headers.get(key),expected[key],name+' security header '+key);
   }
   const body=Buffer.from(await res.arrayBuffer());
   assert(body.length>0,name+' empty body');
   // The currently live release may be older than main. Report hash only; never
   // use this smoke test to promote a different deployment automatically.
   console.log('LIVE_SMOKE: '+name+' HTTP 200; headers PASS; SHA256='+crypto.createHash('sha256').update(body).digest('hex'));
 }
 for(const name of ['portal.html','install-manifest.webmanifest']){
   const res=await fetch(base+'/'+name,{redirect:'error',signal:AbortSignal.timeout(20000)});
   assert.equal(res.status,200,name+' rewrite HTTP status');
   await res.arrayBuffer();
 }
 console.log('LIVE_SMOKE: 8 public assets and 2 rewrites PASS; no customer tokens or API mutations');
})().catch(e=>{console.error('LIVE_SMOKE: failed: '+e.message);process.exitCode=1;});
