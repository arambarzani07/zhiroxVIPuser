import assert from 'node:assert/strict';
import {execFileSync, spawn} from 'node:child_process';
import {randomBytes,randomInt} from 'node:crypto';
import {once} from 'node:events';
import {readFile,mkdtemp,rm,writeFile} from 'node:fs/promises';
import {createRequire} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {setTimeout as sleep} from 'node:timers/promises';

const bin=process.env.VIP_TEST_POSTGRES_BIN;
if(!bin?.startsWith('/')) throw Error('Set VIP_TEST_POSTGRES_BIN to absolute PostgreSQL 17 bin directory');
const pg=process.env.VIP_TEST_PG_MODULE;
if(!pg?.startsWith('/')) throw Error('Set VIP_TEST_PG_MODULE to absolute local pg module directory');
const {Client}=createRequire(import.meta.url)(pg);
const base=new URL('./',import.meta.url);
const gate=await readFile(new URL('credit_policy_metadata_gate.sql',base),'utf8');
const temp=await mkdtemp(join(tmpdir(),'vip-gate-test-'));
const data=join(temp,'db');
const pwfile=join(temp,'password');
const user='vip_test_'+randomBytes(12).toString('hex');
const password=randomBytes(24).toString('hex');
const port=randomInt(25000,61000);
let c,s,exited,stderr='',passes=0;
function pass(x){passes++; console.log('PASS:',x);}
async function snap(){
  await c.query('begin read only');
  try {const {rows}=await c.query(gate); assert.equal(rows.length,1); return rows[0];}
  finally {await c.query('rollback');}
}
async function fixture(file) {
  await c.query(await readFile(new URL(file,base),'utf8'));
}
async function block(sql,id,state,label) {
  await c.query(sql);
  const r=await snap(); assert.equal(r.outcome,'blocked'); assert.equal(r.details[id],state); pass(label);
}
try {
  await writeFile(pwfile,password+'\n',{mode:0o600});
  execFileSync(join(bin,'initdb'),['-D',data,'-U',user,'--auth=scram-sha-256','--pwfile='+pwfile,'--no-locale','--encoding=UTF8']);
  await rm(pwfile);
  s=spawn(join(bin,'postgres'),['-D',data,'-k','',
    '-c','listen_addresses=127.0.0.1','-p',String(port)],{stdio:['ignore','ignore','pipe']});
  s.stderr.setEncoding('utf8').on('data',x=>{stderr+=x;});
  exited=once(s,'exit'); exited.catch(()=>{});
  for(let i=0;i<100;i++){
    c=new Client({host:'127.0.0.1',port,database:'postgres',user,password,ssl:false,
      connectionTimeoutMillis:250,statement_timeout:5000});
    try {await c.connect(); break;} catch(e){c=null;if(i===99||s.exitCode!==null) throw e; await sleep(30);}
  }
  const v=(await c.query('show server_version_num')).rows[0].server_version_num;
  assert.equal(Math.floor(Number(v)/10000),17);
  console.log('PostgreSQL server_version_num:',v);
  await fixture('fixture_01_target_shape.sql');
  const r=await snap();
  assert.equal(r.outcome,'blocked'); assert.equal(r.blockers,8); assert.equal(r.checks,12);
  const missing=['rpc.evaluate_customer_credit_policy','rpc.consume_credit_approval',
    'private.require_tenant_customer','private.enforce_advanced_customer_credit_policy',
    'table.customer_advanced_rules','table.credit_approval_requests','table.credit_approval_decisions',
    'trigger.debts_advanced_credit_policy_guard'];
  for(const name of missing)assert.equal(r.details[name],'missing');
  pass('target-missing contract blocks with all eight structural gaps listed');

  await fixture('fixture_02_complete_metadata_only.sql');
  const good=await snap();
  assert.equal(good.outcome,'metadata_ready');assert.equal(good.checks,12);assert.equal(good.blockers,0);
  pass('complete synthetic catalog passes metadata gate only');

  await block("alter table public.debts disable trigger debts_advanced_credit_policy_guard",
    'trigger.debts_advanced_credit_policy_guard','disabled_or_replica_only','disabled guard blocks');
  await c.query("alter table public.debts enable trigger debts_advanced_credit_policy_guard");
  await block("alter table public.debts enable replica trigger debts_advanced_credit_policy_guard",
    'trigger.debts_advanced_credit_policy_guard','disabled_or_replica_only','replica-only guard blocks');
  await c.query("alter table public.debts enable trigger debts_advanced_credit_policy_guard");
  await block("grant execute on function public.consume_credit_approval(uuid) to anon",
    'rpc.consume_credit_approval','unexpected_execute_grants','anonymous RPC grant blocks');
  await c.query("revoke execute on function public.consume_credit_approval(uuid) from anon");
  await block("revoke execute on function public.consume_credit_approval(uuid) from authenticated",
    'rpc.consume_credit_approval','unexpected_execute_grants','missing authenticated RPC grant blocks');
  await c.query("grant execute on function public.consume_credit_approval(uuid) to authenticated");
  await block("alter table public.credit_approval_requests disable row level security",
    'table.credit_approval_requests','rls_disabled','disabled approval RLS blocks');
  await c.query("alter table public.credit_approval_requests enable row level security");
  await block("alter function public.evaluate_customer_credit_policy(uuid,numeric,numeric) reset search_path",
    'rpc.evaluate_customer_credit_policy','unfixed_search_path','unfixed function search path blocks');
  await c.query("alter function public.evaluate_customer_credit_policy(uuid,numeric,numeric) set search_path to ''");
  await block("alter function public.evaluate_customer_credit_policy(uuid,numeric,numeric) security definer",
    'rpc.evaluate_customer_credit_policy','wrong_signature_or_security_mode','unexpected RPC security mode blocks');
  await c.query('alter function public.evaluate_customer_credit_policy(uuid,numeric,numeric) security invoker');
  await block("drop function public.consume_credit_approval(uuid); create function public.consume_credit_approval(wrong_argument uuid) returns boolean language sql as 'select false'",
    'rpc.consume_credit_approval','wrong_signature_or_security_mode','renamed REST RPC parameter blocks');
  await block('revoke usage on schema private from authenticated',
    'private.require_tenant_customer','missing_private_schema_usage','missing internal schema usage blocks the RPC');
  console.log('PASS COUNT:',passes);
} catch(e) {
  if(stderr)console.error(stderr);
  if(e.stderr)console.error(e.stderr.toString());
  throw e;
} finally {
  if(c)await c.end().catch(()=>{});
  if(s&&s.exitCode===null){s.kill('SIGTERM');await exited.catch(()=>{});}
  await rm(temp,{recursive:true,force:true});
}
