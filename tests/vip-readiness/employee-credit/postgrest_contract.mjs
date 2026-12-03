// Fixture-only PostgREST integration. No hosted URLs, tokens or PII.
import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {createHmac,randomBytes,randomInt} from 'node:crypto';
import {once} from 'node:events';
import {setTimeout as sleep} from 'node:timers/promises';

export async function verifyPostgrest({binary,c,pgPort,admin,approver1,approver2,customer,foreignAdmin,pass}){
 const key=randomBytes(48).toString('base64url');
 const password=randomBytes(32).toString('hex');
 const apiPort=randomInt(24000,61000);
 const root='http://127.0.0.1:'+apiPort;
 await c.query(`
  create role fixture_api login noinherit password '${password}';
  grant authenticated,anon to fixture_api;
  create or replace function auth.uid() returns uuid language sql stable set search_path to '' as $$
   select coalesce(
    nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub',
    nullif(current_setting('fixture.uid',true),'')
   )::uuid
  $$;
 `);
 const server=spawn(binary,[],{env:{
  PGRST_DB_URI:'postgresql://fixture_api:'+password+'@127.0.0.1:'+pgPort+'/postgres?sslmode=disable',
  PGRST_DB_SCHEMAS:'public',PGRST_DB_ANON_ROLE:'anon',PGRST_DB_CONFIG:'false',
  PGRST_JWT_SECRET:key,PGRST_SERVER_HOST:'127.0.0.1',PGRST_SERVER_PORT:String(apiPort),
  PGRST_OPENAPI_MODE:'disabled',PGRST_LOG_LEVEL:'crit',
 },stdio:['ignore','ignore','pipe']});
 // Keep stderr draining, but do not log configuration or ephemeral credentials.
 server.stderr.resume();
 const exited=once(server,'exit');exited.catch(()=>{});
 const jwt=(subject)=>{
  const encode=(x)=>Buffer.from(JSON.stringify(x)).toString('base64url');
  const token=encode({alg:'HS256',typ:'JWT'})+'.'+encode({
   role:'authenticated',sub:subject,exp:Math.floor(Date.now()/1000)+300,
  });
  return token+'.'+createHmac('sha256',key).update(token).digest('base64url');
 };
 const post=async(name,params,actor)=>{
  const response=await fetch(root+'/rpc/'+name,{
   method:'POST',headers:{
    'content-type':'application/json',accept:'application/json',
    ...(actor?{authorization:'Bearer '+jwt(actor)}:{}),
   },body:JSON.stringify(params),signal:AbortSignal.timeout(3000),
  });
  return {status:response.status,body:await response.json()};
 };
 const failure=(r,status,code,message)=>{
  assert.equal(r.status,status);assert.equal(r.body.code,code);
  if(message)assert.equal(r.body.message,message);
 };
 const send=(amount,balance,actor)=>post('request_credit_approval',{
  p_customer_id:customer,p_debt_amount:amount,p_projected_balance:balance,p_reason:'fixture review',
 },actor);
 const decide=(id,actor,decision='approved')=>post('decide_credit_approval',{
  p_request_id:id,p_decision:decision,p_note:'fixture decision',
 },actor);
 const ack=(id,actor)=>post('consume_credit_approval',{p_request_id:id},actor);
 const balance=async()=>Number((await c.query(
  'select public.get_customer_effective_balance($1) value',[customer],
 )).rows[0].value);
 const newRequest=async(amount,actor)=>{
  const r=await send(amount,(await balance())+amount,actor);
  assert.equal(r.status,200,JSON.stringify(r.body));
  assert.match(r.body,/^[0-9a-f-]{36}$/);
  return r.body;
 };

 try {
  // The known anon/auth boundary also demonstrates the schema cache is ready.
  let ready=false;
  for(let i=0;i<100;i++){
   if(server.exitCode!==null)break;
   try{
    const r=await send(202,516);
    if(r.status===401&&r.body.code==='42501'){ready=true;break;}
   }catch{/* server not ready */}
   await sleep(40);
  }
  assert.ok(ready,'PostgREST did not become available with the expected anon policy');
  const authRole=(await c.query("select rolsuper,rolbypassrls,rolinherit from pg_roles where rolname='fixture_api'")).rows[0];
  assert.deepEqual(authRole,{rolsuper:false,rolbypassrls:false,rolinherit:false});
  pass('PostgREST loopback schema cache ready; anonymous writes denied; API login has no elevated authority');

  // The previous SQL-only dataset contains existing amounts; use a fresh amount
  // to make the authoritative request selection unambiguous.
  const request=await newRequest(230,approver1);
  failure(await decide(request,foreignAdmin),400,'P0001','request_not_found');
  failure(await decide(request,approver1),403,'42501','requester_cannot_self_approve');
  assert.deepEqual(await decide(request,admin),{status:200,body:{
   status:'pending',approved_count:1,rejected_count:0,required_approvals:2,
  }});
  assert.deepEqual(await decide(request,approver2),{status:200,body:{
   status:'approved',approved_count:2,rejected_count:0,required_approvals:2,
  }});
  assert.deepEqual(await ack(request,admin),{status:200,body:false});
  const posted=await fetch(root+'/debts',{
   method:'POST',headers:{
    authorization:'Bearer '+jwt(admin),'content-type':'application/json',
   },body:JSON.stringify({customer_id:customer,amount:230,remaining:230,due_date:new Date().toISOString().slice(0,10)}),
   signal:AbortSignal.timeout(3000),
  });
  assert.equal(posted.status,201);
  assert.deepEqual(await ack(request,admin),{status:200,body:true});
  assert.deepEqual(await ack(request,foreignAdmin),{status:200,body:false});
  pass('real HTTP checks security, two independent votes, debt insert, and tenant-scoped consumption');

  const expired=await newRequest(120,admin);
  await c.query("update public.credit_approval_requests set created_at=now()-interval '25 hours' where id=$1",[expired]);
  failure(await decide(expired,admin),400,'P0001','credit_approval_expired');

  const stale=await newRequest(121,admin);
  await c.query('update public.fixture_general_payments set amount=amount+1 where customer_id=$1',[customer]);
  failure(await decide(stale,admin),400,'22023','credit_projection_changed');
  assert.equal((await decide(stale,admin,'rejected')).body.status,'rejected');
  pass('real HTTP delivers exact expiry and changed-balance SQLSTATE/message pairs without accepting the vote');
 } finally{
  if(server.exitCode===null){server.kill('SIGTERM');await exited.catch(()=>{});}
 }
}
