'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const vm=require('node:vm');
const source=fs.readFileSync(path.join(__dirname,'../sw.js'),'utf8');
const handlers=new Map();
let notifications=[],opened=[],events=[],windows=[];
const self={
 location:new URL('https://zhirox.com/sw.js'),
 addEventListener:(type,fn)=>handlers.set(type,fn),
 skipWaiting:()=>events.push('skipWaiting'),
 registration:{showNotification:async(title,options)=>notifications.push({title,options})},
 clients:{claim:async()=>events.push('claim'),matchAll:async()=>windows,openWindow:async target=>opened.push(target)}
};
vm.runInNewContext(source,{self,URL},{timeout:1000});
async function fire(type,data={}){
 let promise;
 handlers.get(type)({...data,waitUntil:p=>{promise=p;}});
 if(promise)await promise;
}
async function push(payload,expectedTitle,expectedBody,expectedUrl){
 await fire('push',{data:{json:()=>payload}});
 const {title,options}=notifications.at(-1);
 assert.equal(title,expectedTitle);assert.equal(options.body,expectedBody);
 assert.equal(options.data.url,expectedUrl);
 assert.equal(options.icon,'./apple-touch-icon.png');assert.equal(options.badge,'./apple-touch-icon.png');
}
(async()=>{
 await fire('install');await fire('activate');assert.deepEqual(events,['skipWaiting','claim']);
 const valid='/index.html?view=notifications&notification=fixture';
 await push({title:'Test market',body:'Test message',url:valid},'Test market','Test message',valid);
 for(const payload of [null,[],false,23,'invalid',{}, {title:{},body:[],url:42}]){
   await push(payload,'ZHIROX','','/index.html');
 }
 await fire('push',{data:{json:()=>{throw Error('invalid JSON');}}});
 assert.equal(notifications.at(-1).title,'ZHIROX');
 await fire('push');assert.equal(notifications.at(-1).options.data.url,'/index.html');
 for(const url of ['https://example.invalid/','//example.invalid/','javascript:alert(1)','data:text/html,example']){
   await push({url},'ZHIROX','','/index.html');
 }
 await push({url:'https://zhirox.com/index.html?view=transactions'},'ZHIROX','','/index.html?view=transactions');
 let closed=0;
 await fire('notificationclick',{notification:{close:()=>closed++,data:{url:valid}}});
 assert.equal(opened.at(-1),valid);assert.equal(closed,1);
 windows=[{navigate:async url=>events.push('navigate:'+url),focus:async()=>events.push('focus')}];
 await fire('notificationclick',{notification:{close:()=>closed++,data:{url:'https://example.invalid/'}}});
 assert.deepEqual(events.slice(-2),['navigate:/index.html','focus']);assert.equal(closed,2);
 await fire('notificationclick',{notification:{close:()=>closed++}});
 assert.deepEqual(events.slice(-2),['navigate:/index.html','focus']);assert.equal(closed,3);
 console.log('PUSH_WORKER: install, activate, payload handling, safe origin, click navigation and focus PASS');
 console.log('PUSH_WORKER: synthetic worker harness only; no real push provider, device or production message');
})().catch(e=>{console.error(e);process.exitCode=1;});
