'use strict';
const {readFileSync} = require('node:fs');
const {resolve} = require('node:path');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const test = require('node:test');

const source = readFileSync(resolve(__dirname, '../app.js'), 'utf8');
function between(start, end) {
  const first = source.indexOf(start);
  const last = source.indexOf(end, first);
  assert(first >= 0 && last > first, 'production function bounds');
  return source.slice(first, last);
}
function fixture() {
  const el = () => ({hidden:true,textContent:'',classList:{add(){},remove(){},contains(){return false;}}});
  const heading = el();
  const copy = el();
  const calls = [];
  const originalUI = {heading:'بچۆرە هەژمارەکەت',copy:'Active link required'};
  heading.textContent = originalUI.heading;
  copy.textContent = originalUI.copy;
  const elements = {};
  const rendered = [];
  const state = {
    API_URL:'mock-only', AbortController, navigator:{onLine:true}, console,
    window:{setTimeout,clearTimeout}, views:{home:{hidden:false}},
    portalAppEl:el(), lockedStateEl:el(), accountBadgeEl:el(),
    marketBrandEl:el(), customerGreetingEl:el(), loadMoreButton:el(),
    headerRefreshButton:{disabled:false}, lastDashboardCheck:0, portalLoadRevision:0, latestFullLoad:0, portalLinkRejected:false,
    portalLoadsInFlight:0, autoDashboardBusy:false, portalInitialized:true,
    setStatus(message, kind) { state.status = {message,kind}; },
    document: {
      getElementById(id) { return elements[id] ??= el(); },
      body:{classList:{contains(){return false;}}}, visibilityState:'visible', querySelector(){return null;},
      querySelectorAll() { return []; },
    },
    fetch: async (_url, options) => {
      const request = JSON.parse(options.body);
      return new Promise((resolve,reject)=> calls.push({
        request, resolve(data, status=200) { resolve({ok:status>=200&&status<300,status,json:async()=>data}); },reject,
      }));
    },
    portalCredentials: offset => ({action:'portal',token:'synthetic',offset}),
    renderPrimaryBalance:data=>rendered.push(data.customer_name),
    renderSummaryMetrics(){},renderMonthlyActivity(){},renderAccountDetails(){},
    renderAccountInsights(){},renderRows(){},initializeStatementDates(){},
    configureNotificationExperience(){},loadNotificationHistory:async()=>{},
    loadNotificationPreferences:async()=>{},resolveLinkToken:()=> 'synthetic',
    activeToken:'synthetic',
  };
  state.lockedStateEl.querySelector = selector => selector === 'h2' ? heading : selector === '.state-copy' ? copy : null;
  const context = vm.createContext(state);
  const executable = between('async function api(payload)', 'function persistedPushCredentials')+
    between('function showLockedPortal()', 'function toLocalIsoDate')+
    between('async function initialize()', "loadMoreButton.addEventListener('click'");
  vm.runInContext(executable, context);
  return {state,calls,rendered,heading,copy,originalUI,run:script=>vm.runInContext(script,context)};
}
const portalData = customer_name => ({customer_name,rows:[],has_more:false});

test('later full refresh cannot be overwritten by older pagination', async ()=>{
  const {calls,rendered,run,state} = fixture();
  const page = run('loadPortal(20, true)').then(()=>null,e=>e.message);
  const refresh = run('loadPortal(0, false)');
  calls[1].resolve(portalData('new'));
  await refresh;
  calls[0].resolve(portalData('old'));
  assert.equal(await page, 'portal_load_superseded');
  assert.deepEqual(rendered,['new']);
  assert.match(state.customerGreetingEl.textContent,/new/);
  assert.equal(state.portalLoadsInFlight,0);
});

test('newer explicitly rejected refresh locks and older success cannot unmask', async ()=>{
  const {calls,rendered,run,state} = fixture();
  const page = run('loadPortal(20, true)').then(()=>null,e=>e.message);
  const refresh = run('refreshPortal()');
  calls[1].resolve({error:'link_unavailable'},404);
  await refresh;
  calls[0].resolve(portalData('old'));
  assert.equal(await page,'portal_load_superseded');
  assert.deepEqual(rendered,[]);
  assert.equal(state.portalAppEl.hidden,true);
  assert.equal(state.lockedStateEl.hidden,false);
});

test('explicit 400/404 link unavailable and outage on startup get different UI', async ()=>{
  for (const [mode,statusCode] of [['network',0],['server',503],['missing',404],['invalid',400]]) {
    const {calls,run,state,heading,copy,originalUI} = fixture();
    const load = run('initialize()');
    if(mode==='network')calls[0].reject(new Error('synthetic offline'));
    else calls[0].resolve({error:'link_unavailable'},statusCode);
    await load;
    assert.equal(state.lockedStateEl.hidden,false);
    assert.equal(state.portalAppEl.hidden,true);
    if(mode==='missing'||mode==='invalid') {
      assert.match(state.status.message,/ڕاگیراوە/);
      assert.equal(heading.textContent,originalUI.heading);
    } else {
      assert.match(state.status.message,/دووبارە/);
      assert.doesNotMatch(state.status.message,/ڕاگیراوە/);
      assert.notEqual(heading.textContent,originalUI.heading);
      assert.notEqual(copy.textContent,originalUI.copy);
    }
  }
});

test('pagination cannot supersede a pending replacement', async ()=>{
  const {calls,rendered,run,state} = fixture();
  const refresh = run('loadPortal(0, false)');
  await assert.rejects(run('loadPortal(20, true)'), {message:'portal_load_superseded'});
  assert.equal(calls.length,1);
  calls[0].resolve(portalData('full'));
  await refresh;
  const page=run('loadPortal(20, true)');
  assert.equal(calls.length,2);
  calls[1].resolve(portalData('next'));
  await page;
  assert.deepEqual(rendered,['full','next']);
  assert.equal(state.portalLoadsInFlight,0);
});

test('a superseded automatic failure does not override a manual refresh', async ()=>{
  const {state,calls,rendered,run} = fixture();
  state.portalAppEl.hidden=false;
  const automatic = run('refreshDashboardIfDue()');
  const refresh = run('refreshPortal()');
  calls[1].resolve(portalData('current'));
  await refresh;
  const success=state.status;
  calls[0].resolve({error:'link_unavailable'},404);
  await automatic;
  assert.deepEqual(rendered,['current']);
  assert.deepEqual(state.status,success);
  assert.equal(state.portalAppEl.hidden,false);
});

test('late explicit rejection from superseded page cannot lock a current view', async ()=>{
  const {state,calls,rendered,run} = fixture();
  const oldPage=run('loadPortal(20, true)');
  const refresh=run('loadPortal()');
  calls[1].resolve(portalData('current'));
  await refresh;
  calls[0].resolve({error:'link_unavailable'},404);
  await assert.rejects(oldPage,{message:'portal_load_superseded'});
  assert.deepEqual(rendered,['current']);
  assert.equal(state.portalAppEl.hidden,false);
  assert.equal(state.portalLinkRejected,false);
});

test('transient manual refresh error keeps the existing view visible', async ()=>{
  const {state,calls,rendered,run} = fixture();
  const load=run('loadPortal()');
  calls[0].resolve(portalData('current'));
  await load;
  const refresh=run('refreshPortal()');
  calls[1].reject(new Error('synthetic connection lost'));
  await refresh;
  assert.deepEqual(rendered,['current']);
  assert.equal(state.portalAppEl.hidden,false);
  assert.equal(state.portalLinkRejected,false);
  assert.match(state.status.message,/نوێکردنەوە سەرکەوتوو نەبوو/);
});
