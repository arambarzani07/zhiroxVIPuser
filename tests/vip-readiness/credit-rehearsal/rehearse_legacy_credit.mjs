import assert from 'node:assert/strict';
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
let c,s,exited,stderr='', passes=0, documentedGaps=0;
const id=i=>'00000000-0000-4000-8000-'+String(i).padStart(12,'0');
const [admin,approver1,approver2,customer,employee,foreignAdmin,foreignCustomer]=[1,2,3,4,5,6,7].map(id);
async function fixture(file){await c.query(await readFile(new URL(file,base),'utf8'));}
async function elevate(){await c.query("reset role; select set_config('fixture.uid','',false)");}
async function as(actor){await elevate();await c.query('set role authenticated');await c.query("select set_config('fixture.uid',$1,false)",[actor]);}
async function scalar(sql,args=[]){return (await c.query(sql,args)).rows[0]?.value;}
async function evaluate(cid,amount,projection){return scalar('select public.evaluate_customer_credit_policy($1,$2,$3) value',[cid,amount,projection]);}
async function ask(cid,amount,projection){return scalar('select public.request_credit_approval($1,$2,$3) value',[cid,amount,projection]);}
async function decide(req,choice='approved'){return scalar('select public.decide_credit_approval($1,$2) value',[req,choice]);}
async function consume(req){return scalar('select public.consume_credit_approval($1) value',[req]);}
async function debt(cid,amount,days=0){
  return c.query('insert into public.debts(customer_id,amount,remaining,due_date) values($1,$2,$2,current_date+$3::int)',[cid,amount,days]);
}
async function status(req){return scalar('select status value from public.credit_approval_requests where id=$1',[req]);}
function pass(x){passes++;console.log('PASS:',x);}
function gap(x){documentedGaps++;console.log('GAP CONFIRMED:',x);}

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
 await fixture('00_synthetic_foundation.fixture.sql');
 await fixture('10_legacy_credit_extract.fixture.sql');
 await c.query('insert into public.customer_advanced_rules(customer_id,admin_id,manager_approval_amount,two_step_approval_amount,max_debt_days) values ($1,$2,100,200,30)',[customer,admin]);
 await as(employee);
 assert.equal((await evaluate(customer,50,50)).decision,'allowed');
 await debt(customer,50);
 pass('same-tenant employee preflight and unapproved ordinary debt write');
 await as(foreignAdmin);
 await assert.rejects(evaluate(customer,50,100),{code:'P0002'});
 await assert.rejects(debt(customer,25),{code:'42501'});
 pass('foreign-tenant customer preflight and debt insert fail closed');
 await elevate();
 await c.query('update public.customer_advanced_rules set credit_frozen=true where customer_id=$1',[customer]);
 await as(employee);
 assert.equal((await evaluate(customer,50,100)).reason,'credit_frozen');
 await assert.rejects(debt(customer,50),{code:'42501',message:'customer_credit_frozen'});
 pass('frozen policy rejects preflight and direct write');
 await elevate();
 await c.query("update public.customer_advanced_rules set credit_frozen=false,watch_status='blacklist' where customer_id=$1",[customer]);
 await as(employee);
 assert.equal((await evaluate(customer,50,100)).reason,'blacklist');
 await assert.rejects(debt(customer,50),{code:'42501',message:'customer_blacklisted'});
 pass('blacklist rejects preflight and direct write');
 await elevate();
 await c.query("update public.customer_advanced_rules set watch_status='normal' where customer_id=$1",[customer]);
 await as(employee);
 await assert.rejects(debt(customer,10,31),{code:'22023',message:'max_debt_days_exceeded'});
 pass('configured maximum debt age enforced by server');
 const threshold=await evaluate(customer,100,150);
 assert.equal(threshold.decision,'approval_required');assert.equal(threshold.required_approvals,1);
 await assert.rejects(debt(customer,100),{code:'42501',message:'credit_approval_required'});
 pass('inclusive configured amount threshold requires prior approval');

 await assert.rejects(ask(customer,100,150),{code:'42501'});
 gap('ordinary same-tenant employee request is blocked by legacy approval-request insert policy');

 await as(admin);
 const approved=await ask(customer,100,150);
 assert.equal((await decide(approved)).status,'approved');
 assert.equal((await evaluate(customer,100,150)).reason,'approved_request');
 await c.query('begin');
 await debt(customer,100);
 assert.equal(await status(approved),'consumed');
 await c.query('rollback');
 assert.equal(await status(approved),'approved');
 await debt(customer,100);
 assert.equal(await status(approved),'consumed');
 assert.equal(await consume(approved),false);
 await assert.rejects(debt(customer,100),{code:'42501',message:'credit_approval_required'});
 assert.equal(await scalar('select count(*)::int value from public.debts'),2);
 pass('approved insert/consumption are atomic; rollback preserves approval; completed approval is single-use');

 const two=await ask(customer,200,350);
 await assert.rejects(decide(two),{code:'42501',message:'requester_cannot_self_approve'});
 pass('two-review rule denies requester self-approval');
 await as(approver1);
 await assert.rejects(decide(two),{code:'P0001',message:'request_not_found'});
 await as(approver2);
 await assert.rejects(decide(two),{code:'P0001',message:'request_not_found'});
 await as(admin);
 assert.equal(await status(two),'pending');
 await assert.rejects(debt(customer,200),{code:'42501',message:'credit_approval_required'});
 gap('both authorized employee reviewers get request_not_found; the request stays pending');

 // Deterministic synthetic accounting effect: raw outstanding = 150, effective = 115
 // after a general payment of 35. This is a modeled input, not a hosted function call.
 const mismatch=await ask(customer,110,225);
 assert.equal((await decide(mismatch)).status,'approved');
 assert.equal((await evaluate(customer,110,225)).reason,'approved_request');
 await assert.rejects(debt(customer,110),{code:'42501',message:'credit_approval_required'});
 assert.equal(await status(mismatch),'approved');
 gap('approved canonical effective-balance projection is rejected when legacy raw balance differs');

 // Review-only candidate loaded from exact legacy trigger source; not deployable SQL.
 const legacy = await readFile(new URL('10_legacy_credit_extract.fixture.sql',base),'utf8');
 const functionStart = legacy.indexOf('create or replace function private.enforce_advanced_customer_credit_policy()');
 const functionEnd = legacy.indexOf('\nrevoke all on function private.enforce_advanced_customer_credit_policy()',functionStart);
 assert.ok(functionStart>0 && functionEnd>functionStart);
 const original = legacy.slice(functionStart,functionEnd);
 const rawBalance = '    select coalesce(sum(d.remaining),0)+new.amount\n'
   +'    into v_projected_balance\n'
   +'    from public.debts d\n'
   +'    where d.customer_id=new.customer_id\n'
   +'      and coalesce(d.is_deleted,false)=false;';
 assert.equal(original.split(rawBalance).length,2);
 const replacement = (await readFile(new URL('candidate_effective_balance.fragment.txt',base),'utf8')).trimEnd();
 const candidate = original.replace(rawBalance,replacement);
 await elevate();
 await c.query(candidate);
 await as(admin);
 await assert.rejects(debt(customer,110),{code:'55000',message:'credit_balance_unavailable'});
 assert.equal(await status(mismatch),'approved');
 pass('candidate refuses the approved write when canonical helper is missing');
 await elevate();
 await fixture('20_synthetic_effective_balance.fixture.sql');
 assert.equal(await scalar('select public.get_customer_effective_balance($1) value',[customer]),'115');
 await as(admin);
 await c.query("select set_config('fixture.balance_missing','yes',false)");
 await assert.rejects(debt(customer,110),{code:'55000',message:'credit_balance_unavailable'});
 assert.equal(await status(mismatch),'approved');
 await c.query("select set_config('fixture.balance_missing','no',false)");
 pass('candidate refuses a null canonical amount without consuming the approval');

 await as(foreignAdmin);
 await assert.rejects(debt(customer,110),{code:'42501',message:'cross_tenant_debt_write'});
 await as(admin);
 assert.equal(await status(mismatch),'approved');
 await c.query('begin');
 await debt(customer,110);
 assert.equal(await status(mismatch),'consumed');
 await c.query('rollback');
 assert.equal(await status(mismatch),'approved');
 await debt(customer,110);
 assert.equal(await status(mismatch),'consumed');
 await assert.rejects(debt(customer,110),{code:'42501',message:'credit_approval_required'});
 pass('candidate uses canonical balance, preserves tenant denial, rollback and single-use approval');

 console.log('EXPECTED BEHAVIOR PASS:',passes,'LEGACY GAPS CONFIRMED:',documentedGaps);
} catch(e){if(stderr)console.error(stderr);if(e.stderr)console.error(e.stderr.toString());throw e;}
finally{
 if(c)await c.end().catch(()=>{});
 if(s&&s.exitCode===null){s.kill('SIGTERM');await exited.catch(()=>{});}
 await rm(temp,{recursive:true,force:true});
}
