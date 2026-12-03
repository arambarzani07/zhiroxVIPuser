import assert from 'node:assert/strict';
import {verifyPostgrest} from './postgrest_contract.mjs';
import {execFileSync, spawn} from 'node:child_process';
import {randomBytes,randomInt} from 'node:crypto';
import {once} from 'node:events';
import {readFile,mkdtemp,rm,writeFile} from 'node:fs/promises';
import {createRequire} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {setTimeout as sleep} from 'node:timers/promises';
const bin=process.env.VIP_TEST_POSTGRES_BIN, pg=process.env.VIP_TEST_PG_MODULE;
if(!bin?.startsWith('/') || !pg?.startsWith('/')) throw Error('Set absolute VIP_TEST_POSTGRES_BIN and VIP_TEST_PG_MODULE');
const {Client}=createRequire(import.meta.url)(pg);
const base=new URL('./',import.meta.url);
const temp=await mkdtemp(join(tmpdir(),'vip-credit-rehearsal-')), data=join(temp,'db'), pwfile=join(temp,'password');
const user='vip_test_'+randomBytes(12).toString('hex'), password=randomBytes(24).toString('hex'),port=randomInt(25000,61000);
let c,s,exited,stderr='', passes=0;
const id=i=>'00000000-0000-4000-8000-'+String(i).padStart(12,'0');
const [admin,approver1,approver2,customer,employee,foreignAdmin,foreignCustomer]=[1,2,3,4,5,6,7].map(id);
async function fixture(file){await c.query(await readFile(new URL(file,base),'utf8'));}
async function elevate(){await c.query("reset role; select set_config('fixture.uid','',false)");}
async function as(actor){await elevate();await c.query('set role authenticated');await c.query("select set_config('fixture.uid',$1,false)",[actor]);}
async function scalar(sql,args=[]){return (await c.query(sql,args)).rows[0]?.value;}
async function evaluate(cid,amount,projection){return scalar('select public.evaluate_customer_credit_policy($1,$2,$3) value',[cid,amount,projection]);}
async function ask(cid,amount,projection){return scalar('select public.request_credit_approval(p_projected_balance=>$3,p_customer_id=>$1,p_debt_amount=>$2) value',[cid,amount,projection]);}
async function decide(req,choice='approved'){return scalar('select public.decide_credit_approval(p_decision=>$2,p_request_id=>$1) value',[req,choice]);}
async function consume(req){return scalar('select public.consume_credit_approval($1) value',[req]);}
async function debt(cid,amount,days=0){
  return c.query('insert into public.debts(customer_id,amount,remaining,due_date) values($1,$2,$2,current_date+$3::int)',[cid,amount,days]);
}
async function status(req){return scalar('select status value from public.credit_approval_requests where id=$1',[req]);}
function pass(x){passes++;console.log('PASS:',x);}

try {
 await writeFile(pwfile,password+'\n',{mode:0o600});
 execFileSync(join(bin,'initdb'),['-D',data,'-U',user,'--auth=scram-sha-256','--pwfile='+pwfile,'--no-locale','--encoding=UTF8']);
 await rm(pwfile);
 s=spawn(join(bin,'postgres'),['-D',data,'-k','','-c','listen_addresses=127.0.0.1','-p',String(port)],
  {stdio:['ignore','ignore','pipe']});
 s.stderr.setEncoding('utf8').on('data',x=>{stderr+=x;});
 exited=once(s,'exit');exited.catch(()=>{});
 for(let i=0;i<100;i++){
  c=new Client({host:'127.0.0.1',port,database:'postgres',user,password,ssl:false,
   connectionTimeoutMillis:250,statement_timeout:5000});
  try{await c.connect();break;}catch(e){c=null;if(i===99||s.exitCode!==null)throw e;await sleep(30);}
 }
 const version=await scalar('select current_setting($1) value',['server_version_num']);
 assert.equal(Math.floor(Number(version)/10000),17);
 console.log('PostgreSQL server_version_num:',version);
 await fixture('../credit-rehearsal/00_synthetic_foundation.fixture.sql');
 await fixture('../credit-rehearsal/10_legacy_credit_extract.fixture.sql');
 await fixture('synthetic_operational_permissions.fixture.sql');
 await fixture('../credit-rehearsal/20_synthetic_effective_balance.fixture.sql');
 await c.query('insert into public.debts(customer_id,amount,remaining,due_date) values($1,150,150,current_date)',[customer]);
 await c.query('insert into public.customer_advanced_rules(customer_id,admin_id,manager_approval_amount,two_step_approval_amount,max_debt_days) values ($1,$2,100,200,30)',[customer,admin]);
 await as(approver1);
 await assert.rejects(ask(customer,200,315),{code:'42501'});
 await as(admin);
 const legacyPending=await ask(customer,210,325);
 await as(approver1);
 await assert.rejects(decide(legacyPending),{code:'P0001',message:'request_not_found'});
 pass('genuine legacy employee request and reviewer failures reproduced');

 await elevate();
 await fixture('candidate_employee_credit.fixture.sql');
 const legacy = await readFile(new URL('../credit-rehearsal/10_legacy_credit_extract.fixture.sql',base),'utf8');
 const functionStart = legacy.indexOf('create or replace function private.enforce_advanced_customer_credit_policy()');
 const functionEnd = legacy.indexOf('\nrevoke all on function private.enforce_advanced_customer_credit_policy()',functionStart);
 assert.ok(functionStart>0 && functionEnd>functionStart);
 const rawBalance = '    select coalesce(sum(d.remaining),0)+new.amount\n'
   +'    into v_projected_balance\n'
   +'    from public.debts d\n'
   +'    where d.customer_id=new.customer_id\n'
   +'      and coalesce(d.is_deleted,false)=false;';
 const original=legacy.slice(functionStart,functionEnd);
 assert.equal(original.split(rawBalance).length,2);
 const fragment=(await readFile(new URL('../credit-rehearsal/candidate_effective_balance.fragment.txt',base),'utf8')).trimEnd();
 await c.query(original.replace(rawBalance,fragment));

 await fixture('credit_writer_scope.fixture.sql');
 const writer='vip_fixture_credit_writer';
 const role=(await c.query(
  'select rolcanlogin,rolsuper,rolcreaterole,rolcreatedb,rolbypassrls from pg_roles where rolname=$1',[writer],
 )).rows[0];
 assert.deepEqual(role,{rolcanlogin:false,rolsuper:false,rolcreaterole:false,rolcreatedb:false,rolbypassrls:false});
 for(const actor of ['authenticated','anon']){
  assert.equal(await scalar("select pg_has_role($1,$2,'MEMBER') value",[actor,writer]),false);
 }
 for(const table of ['profiles','debts','credit_approval_requests','credit_approval_decisions','customer_advanced_rules']){
  assert.equal(await scalar("select has_table_privilege($1,$2,'DELETE,TRUNCATE') value",[writer,'public.'+table]),false);
 }
 assert.equal(await scalar("select has_column_privilege($1,'public.credit_approval_requests','projected_balance','UPDATE') value",[writer]),false);
 assert.equal(await scalar("select has_column_privilege($1,'public.credit_approval_requests','consumed_at','UPDATE') value",[writer]),false);
 assert.equal(await scalar("select has_column_privilege($1,'public.credit_approval_requests','status','UPDATE') value",[writer]),true);
 assert.deepEqual((await c.query(
  "select proname from pg_proc where proowner=(select oid from pg_roles where rolname=$1) order by proname",[writer],
 )).rows.map(x=>x.proname),['vip_stage_decide_credit_approval','vip_stage_request_credit_approval']);
 pass('credit helpers have a non-login owner without bypass or consumption privileges');

 await c.query(`insert into public.credit_approval_requests
   (admin_id,customer_id,debt_amount,projected_balance,requested_by) values($1,$2,123,123,$1)`,
   [foreignAdmin,foreignCustomer]);
 // Direct internal role inspection is done by the disposable database owner,
 // not through an authenticated client or the PostgREST login.
 await c.query('set role vip_fixture_credit_writer');
 try {
  assert.equal(await scalar('select count(*)::int value from public.credit_approval_requests'),0);
  await c.query("select set_config('fixture.uid',$1,false)",[admin]);
  assert.equal(await scalar('select count(*)::int value from public.profiles where id=$1',[customer]),1);
  assert.equal(await scalar('select count(*)::int value from public.profiles where id=$1',[foreignCustomer]),0);
  assert.equal(await scalar('select count(*)::int value from public.credit_approval_requests where admin_id=$1',[foreignAdmin]),0);
  assert.equal(await scalar('select count(*)::int value from public.credit_approval_requests where admin_id=$1',[admin]),1);
 } finally { await elevate(); }
 pass('internal writer sees no rows without an actor and only its synthetic tenant with an actor');

 const signatures=(await c.query("select proname,proargnames,prosecdef from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and proname in ('request_credit_approval','decide_credit_approval','consume_credit_approval') order by proname")).rows;
 assert.deepEqual(signatures.map(x=>[x.proname,x.proargnames,x.prosecdef]),[
  ['consume_credit_approval',['p_request_id'],false],['decide_credit_approval',['p_request_id','p_decision','p_note'],false],
  ['request_credit_approval',['p_customer_id','p_debt_amount','p_projected_balance','p_reason'],false]]);
 await c.query('set role anon');
 await assert.rejects(ask(customer,200,315),{code:'42501'});
 await assert.rejects(decide(legacyPending),{code:'42501'});
 await assert.rejects(consume(legacyPending),{code:'42501'});
 pass('original named public invoker signatures retained; anonymous calls denied');

 await as(approver1);
 await assert.rejects(ask(customer,200,350),{code:'22023',message:'credit_projection_changed'});
 await assert.rejects(ask(customer,'NaN',315),{code:'22023',message:'invalid_amount'});
 await assert.rejects(ask(customer,60,175),{code:'P0001',message:'approval_not_required'});
 const req=await ask(customer,200,315);
 assert.equal(await status(req),'pending');
 assert.equal(await scalar('select projected_balance value from public.credit_approval_requests where id=$1',[req]),'315');
 pass('permitted employee can request at verified canonical balance; stale, NaN and below threshold denied');

 const inactive=id(8),unapproved=id(9),overrideDenied=id(10);
 for(const actor of [employee,inactive,unapproved,customer]){
  await as(actor);
  await assert.rejects(ask(customer,202,317),{code:'42501',message:'forbidden'});
  await assert.rejects(decide(req),{code:'42501',message:'forbidden'});
 }
 await as(overrideDenied);
 assert.equal(await scalar('select can_set_debt_limit value from public.profiles where id=$1',[overrideDenied]),true);
 await assert.rejects(decide(req),{code:'42501',message:'forbidden'});
 pass('missing grants, inactive/unapproved actors and stale profile grant are denied');

 await elevate();
 await c.query("update public.profiles set subscription_end=now()-interval '1 day' where id=$1",[admin]);
 await as(approver2);
 await assert.rejects(ask(customer,202,317),{code:'42501',message:'forbidden'});
 await assert.rejects(decide(req),{code:'42501',message:'forbidden'});
 await elevate();
 await c.query('update public.profiles set subscription_end=null where id=$1',[admin]);
 pass('otherwise entitled users cannot act under inactive operational tenancy');

 await as(foreignAdmin);
 await assert.rejects(ask(customer,200,315),{code:'P0002',message:'customer_not_found'});
 await assert.rejects(decide(req),{code:'P0001',message:'request_not_found'});
 assert.equal(await consume(req),false);
 pass('foreign tenant cannot request, decide, or acknowledge another tenant approval');

 await as(approver1);
 await assert.rejects(decide(req),{code:'42501',message:'requester_cannot_self_approve'});
 assert.equal(await consume(req),false);
 await as(admin);
 assert.equal((await decide(req)).status,'pending');
 await assert.rejects(decide(req,'rejected'),{code:'P0001',message:'already_decided'});
 assert.equal(await scalar('select decision value from public.credit_approval_decisions where request_id=$1 and actor_id=$2',[req,admin]),'approved');
 await as(approver2);
 assert.deepEqual(await decide(req),{approved_count:2,rejected_count:0,required_approvals:2,status:'approved'});
 await assert.rejects(decide(req),{code:'P0001',message:'request_not_found'});
 pass('two distinct authorized reviewers, no requester self-vote, duplicate immutable, terminal locked');

 // Request is now approved but acknowledgment must not alter it; the guard remains sole consumer.
 assert.equal(await consume(req),false);
 assert.equal(await status(req),'approved');
 await c.query('begin');
 await debt(customer,200);
 assert.equal(await consume(req),true);
 await c.query('rollback');
 assert.equal(await consume(req),false);
 await debt(customer,200);
 assert.equal(await consume(req),true);
 await assert.rejects(debt(customer,200),{code:'42501',message:'credit_approval_required'});
 await as(foreignAdmin);
 assert.equal(await consume(req),false);
 pass('only debt guard consumes; rollback and repeat deny; acknowledgment cannot consume or cross tenant');

 await as(admin);
 const one=await ask(customer,100,415);
 assert.equal((await decide(one)).status,'approved');
 const rejected=await ask(customer,108,423);
 assert.equal((await decide(rejected,'rejected')).status,'rejected');
 await assert.rejects(decide(rejected),{code:'P0001',message:'request_not_found'});
 pass('legacy single-review admin self-approval retained; rejection is final');

 for(const table of ['credit_approval_requests','credit_approval_decisions']){
   for(const permission of ['INSERT','UPDATE','DELETE','TRUNCATE'])
     assert.equal(await scalar("select has_table_privilege(current_user,$1,$2) value",['public.'+table,permission]),false);
 }
 pass('authenticated table writes revoked without widening table policies');

 // First vote holds row lock while independent connection sends the second vote.
 const race=await ask(customer,200,515);
 await as(approver1);
 await c.query('begin');
 assert.equal((await decide(race)).status,'pending');
 const worker=new Client({host:'127.0.0.1',port,database:'postgres',user,password,ssl:false,
   connectionTimeoutMillis:1000,statement_timeout:5000});
 const monitor=new Client({host:'127.0.0.1',port,database:'postgres',user,password,ssl:false,
   connectionTimeoutMillis:1000,statement_timeout:5000});
 try {
  await Promise.all([worker.connect(),monitor.connect()]);
  await worker.query('set role authenticated');
  await worker.query("select set_config('fixture.uid',$1,false)",[approver2]);
  const pending=worker.query("select public.decide_credit_approval($1,'approved') value",[race]);
  pending.catch(()=>{});
  // Own sessions share the PostgreSQL login, so wait state can be observed by PID.
  let seen=false;
  for(let i=0;i<100;i++){
   if((await monitor.query("select wait_event_type from pg_stat_activity where pid=$1",[worker.processID])).rows[0]?.wait_event_type==='Lock'){seen=true;break;}
   await sleep(10);
  }
  assert.equal(seen,true);
  await c.query('commit');
  const r=(await pending).rows[0].value;
  assert.equal(r.status,'approved');assert.equal(r.approved_count,2);
  assert.equal(await scalar('select count(*)::int value from public.credit_approval_decisions where request_id=$1',[race]),2);
 }finally{await c.query('rollback').catch(()=>{});await Promise.allSettled([worker.end(),monitor.end()]);}
 pass('two live local connections serialize voting and approve with exactly two votes');

 // Baseline is the existing 24h creation window, not time since approval.
 await as(admin);
 const expiredPending=await ask(customer,110,425);
 const valid=await ask(customer,111,426);
 const expiredApproved=await ask(customer,112,427);
 assert.equal((await decide(expiredApproved)).status,'approved');
 await elevate();
 await c.query('begin');
 try {
  await c.query("update public.credit_approval_requests set created_at=now()-interval '24 hours' where id in ($1,$2)",[expiredPending,expiredApproved]);
  await c.query("update public.credit_approval_requests set created_at=now()-interval '24 hours'+interval '1 millisecond' where id=$1",[valid]);
  await as(admin);
  // Recover between expected PostgreSQL errors without advancing transaction time.
  await c.query('savepoint before_vote');
  await assert.rejects(decide(expiredPending),{code:'P0001',message:'credit_approval_expired'});
  await c.query('rollback to before_vote');
  assert.equal(await status(expiredPending),'pending');
  assert.equal(await scalar('select count(*)::int value from public.credit_approval_decisions where request_id=$1',[expiredPending]),0);
  assert.equal((await decide(valid)).status,'approved');
  assert.equal((await evaluate(customer,111,426)).approved_request_id,valid);
  assert.equal((await evaluate(customer,112,427)).decision,'approval_required');
  await c.query('savepoint before_debt');
  await assert.rejects(debt(customer,112),{code:'42501',message:'credit_approval_required'});
  await c.query('rollback to before_debt');
  assert.equal(await status(expiredApproved),'approved');
 }finally{await c.query('rollback');}
 pass('review, evaluator and guard agree at the exact 24h cutoff; expiry leaves state intact');

 await as(approver1);
 const stale=await ask(customer,201,516);
 await as(approver2);
 assert.equal((await decide(stale)).status,'pending');
 await elevate();
 await c.query("update public.fixture_general_payments set amount=amount+1 where customer_id=$1",[customer]);
 await as(admin);
 await assert.rejects(decide(stale),{code:'22023',message:'credit_projection_changed'});
 assert.equal(await status(stale),'pending');
 assert.equal(await scalar('select count(*)::int value from public.credit_approval_decisions where request_id=$1',[stale]),1);
 assert.equal((await decide(stale,'rejected')).status,'rejected');
 pass('balance change between reviews prevents approval; legitimate rejection still available');

 const unavailable=await ask(customer,109,423);
 await c.query("select set_config('fixture.balance_missing','yes',false)");
 try{
  await assert.rejects(decide(unavailable),{code:'55000',message:'credit_balance_unavailable'});
  assert.equal(await status(unavailable),'pending');
  assert.equal(await scalar('select count(*)::int value from public.credit_approval_decisions where request_id=$1',[unavailable]),0);
 }finally{await c.query("select set_config('fixture.balance_missing','',false)");}
 assert.equal((await decide(unavailable)).status,'approved');
 pass('unavailable canonical balance fails closed; restoring it permits valid approval');

 const postgrest=process.env.VIP_TEST_POSTGREST_BIN;
 if(postgrest){
  assert.ok(postgrest.startsWith('/'),'Use an absolute PostgREST binary path');
  await elevate();
  await verifyPostgrest({binary:postgrest,c,pgPort:port,admin,approver1,approver2,customer,foreignAdmin,pass});
 }
 console.log('SCENARIO GROUPS PASSED:',passes);
} catch(e){if(stderr)console.error(stderr);if(e.stderr)console.error(e.stderr.toString());throw e;}
finally{
 if(c)await c.end().catch(()=>{});
 if(s&&s.exitCode===null){s.kill('SIGTERM');await exited.catch(()=>{});}
 await rm(temp,{recursive:true,force:true});
}
