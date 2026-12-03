// Runs only against a fresh local disposable PostgreSQL cluster.
import assert from 'node:assert/strict';
import {execFileSync, spawn} from 'node:child_process';
import {createHmac, randomBytes, randomInt} from 'node:crypto';
import {once} from 'node:events';
import {mkdtemp, readFile, rm, writeFile} from 'node:fs/promises';
import {createRequire} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {setTimeout as sleep} from 'node:timers/promises';

const bin = process.env.VIP_TEST_POSTGRES_BIN, pg = process.env.VIP_TEST_PG_MODULE;
if (!bin?.startsWith('/') || !pg?.startsWith('/')) throw Error('Set absolute VIP_TEST_POSTGRES_BIN and VIP_TEST_PG_MODULE');
const {Client} = createRequire(import.meta.url)(pg);
const temp = await mkdtemp(join(tmpdir(), 'vip-inbox-rehearsal-'));
const data = join(temp, 'db'), pwfile = join(temp, 'password');
const user = 'vip_inbox_' + randomBytes(8).toString('hex'), password = randomBytes(24).toString('hex');
const port = randomInt(25000, 61000);
const id = i => '00000000-0000-4000-8000-' + String(i).padStart(12, '0');
const [admin, reviewer, reviewer2, customer, employee, otherAdmin, otherCustomer, inactive, unapproved, denied] =
  Array.from({length: 10}, (_, i) => id(i + 1));
let c, server, exited, passes = 0;
const role = async (name, actor = '') => {
  await c.query('reset role');
  await c.query("select set_config('fixture.uid',$1,false)", [actor]);
  if (name === 'authenticated') await c.query('set role authenticated');
  if (name === 'anon') await c.query('set role anon');
};
const result = async (sql, args = []) => (await c.query(sql, args)).rows[0]?.value;
const inbox = async limit => result(limit === undefined
  ? 'select public.get_credit_approval_inbox() value'
  : 'select public.get_credit_approval_inbox(p_limit=>$1) value', limit === undefined ? [] : [limit]);
const pass = name => console.log('PASS', ++passes, name);

async function verifyHttp(binary) {
  assert.ok(binary.startsWith('/'),'Use an absolute PostgREST binary path');
  await role('owner');
  const apiPassword = randomBytes(24).toString('hex');
  const key = randomBytes(48).toString('base64url');
  let apiPort;
  do { apiPort = randomInt(25000,61000); } while (apiPort === port);
  await c.query(`
    create role fixture_api login noinherit password '${apiPassword}';
    grant authenticated, anon to fixture_api;
    create or replace function auth.uid() returns uuid language sql stable set search_path to '' as $$
      select (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid
    $$;
  `);
  const api = spawn(binary, [], {env:{
    PGRST_DB_URI:'postgresql://fixture_api:'+apiPassword+'@127.0.0.1:'+port+'/postgres?sslmode=disable',
    PGRST_DB_SCHEMAS:'public', PGRST_DB_ANON_ROLE:'anon', PGRST_DB_CONFIG:'false',
    PGRST_JWT_SECRET:key, PGRST_SERVER_HOST:'127.0.0.1', PGRST_SERVER_PORT:String(apiPort),
    PGRST_OPENAPI_MODE:'disabled', PGRST_LOG_LEVEL:'crit',
  },stdio:['ignore','ignore','ignore']});
  const done = once(api,'exit'); done.catch(()=>{});
  const token = sub => {
    const encode = payload => Buffer.from(JSON.stringify(payload)).toString('base64url');
    const msg = encode({alg:'HS256',typ:'JWT'}) + '.' +
      encode({role:'authenticated',sub,exp:Math.floor(Date.now()/1000)+300});
    return msg+'.'+createHmac('sha256',key).update(msg).digest('base64url');
  };
  const get = async (actor, limit = 4) => {
    const response = await fetch('http://127.0.0.1:'+apiPort+'/rpc/get_credit_approval_inbox',{
      method:'POST', headers:{'content-type':'application/json',
        ...(actor ? {authorization:'Bearer '+token(actor)} : {})},
      body:JSON.stringify({p_limit:limit}), signal:AbortSignal.timeout(3000),
    });
    return {status:response.status,body:await response.json()};
  };
  try {
    let ready;
    for (let i=0;i<100 && api.exitCode===null;i++) {
      try { ready=await get(); if (ready.status===401 && ready.body.code==='42501') break; } catch {}
      await sleep(40);
    }
    assert.equal(ready?.status,401);
    const [a,b,blocked] = await Promise.all([get(admin),get(otherAdmin),get(denied)]);
    assert.equal(a.status,200);
    assert.deepEqual(a.body.slice(0,3).map(x=>x.id),[id(12),id(11),id(14)]);
    assert.deepEqual(Object.keys(a.body[0]).sort(),
      ['approved_count','customer_id','customer_name','debt_amount','id','required_approvals','status']);
    assert.equal(b.status,200);
    assert.deepEqual(b.body.map(x=>x.id),[id(15)]);
    assert.equal(blocked.status,403);
    assert.equal(blocked.body.code,'42501');
    pass('real PostgREST honors named limit, array response, anonymous denial and tenant/JWT scope');
  } finally {
    if (api.exitCode===null) { api.kill('SIGTERM'); await done.catch(()=>{}); }
  }
}

try {
  await writeFile(pwfile, password + '\n', {mode: 0o600});
  execFileSync(join(bin,'initdb'), ['-D',data,'-U',user,'--auth=scram-sha-256','--pwfile='+pwfile,'--no-locale','--encoding=UTF8']);
  await rm(pwfile);
  server = spawn(join(bin,'postgres'), ['-D',data,'-k','','-c','listen_addresses=127.0.0.1','-p',String(port)],
    {stdio:['ignore','ignore','ignore']});
  exited = once(server,'exit'); exited.catch(()=>{});
  for (let n=0; n<100; n++) {
    const attempt = new Client({host:'127.0.0.1',port,database:'postgres',user,password,ssl:false,
      connectionTimeoutMillis:300,statement_timeout:5000});
    try { await attempt.connect(); c = attempt; break; }
    catch (e) {
      await attempt.end().catch(()=>{});
      if (n === 99 || server.exitCode !== null) throw e;
      await sleep(35);
    }
  }
  const identity = (await c.query("select host(inet_server_addr()) host, current_setting('data_directory') directory, current_setting('server_version_num') version")).rows[0];
  assert.equal(identity.host, '127.0.0.1');
  assert.equal(identity.directory, data);
  assert.equal(Math.floor(Number(identity.version)/10000),17);
  for (const file of ['../credit-rehearsal/00_synthetic_foundation.fixture.sql',
    '../credit-rehearsal/10_legacy_credit_extract.fixture.sql',
    '../employee-credit/synthetic_operational_permissions.fixture.sql',
    '../credit-rehearsal/20_synthetic_effective_balance.fixture.sql',
    '../employee-credit/candidate_employee_credit.fixture.sql',
    '../employee-credit/credit_writer_scope.fixture.sql']) {
    await c.query(await readFile(new URL(file,import.meta.url),'utf8'));
  }
  // Only the fixture contract lacks name/phone; seed synthetic values.
  await c.query("alter table public.profiles add column name text not null default 'Fixture name', add column phone text not null default '000-fixture';");
  await c.query(await readFile(new URL('./candidate_credit_inbox.fixture.sql',import.meta.url),'utf8'));
  await c.query(`insert into public.credit_approval_requests
    (id, admin_id, customer_id, debt_amount, projected_balance, required_approvals, status, requested_by, created_at) values
    ($1,$7,$8,1000,1100,1,'pending',$7,now()-interval '1 minute'),
    ($2,$7,$8,1001,1100,1,'pending',$7,now()-interval '1 minute'),
    ($3,$7,$8,1002,1100,1,'pending',$7,now()-interval '25 hours'),
    ($4,$7,$8,1003,1100,2,'pending',$9,now()-interval '2 minutes'),
    ($5,$10,$11,9900,1100,1,'pending',$10,now()),
    ($6,$7,$11,9901,1100,1,'pending',$7,now())`,
    [id(11),id(12),id(13),id(14),id(15),id(16),admin,customer,reviewer,otherAdmin,otherCustomer]);
  await c.query("insert into public.credit_approval_decisions(request_id,actor_id,decision) values($1,$2,'approved')", [id(14),reviewer2]);

  await role('anon');
  await assert.rejects(inbox(), {code:'42501'});
  for (const actor of ['',employee,inactive,unapproved,denied,customer]) {
    await role('authenticated',actor);
    await assert.rejects(inbox(), {code:'42501'});
  }
  pass('anonymous and unauthorized authenticated actors denied, including explicit permission override');

  await role('authenticated',admin);
  const rows = await inbox();
  assert.deepEqual(rows.map(x=>x.id), [id(12),id(11),id(14),id(13)]);
  assert.deepEqual(rows.map(x=>x.status), ['pending','pending','pending','expired']);
  assert.deepEqual(Object.keys(rows[0]).sort(), ['approved_count','customer_id','customer_name','debt_amount','id','required_approvals','status']);
  assert.equal(rows[2].approved_count, 1);
  assert.equal(rows[0].customer_name,'Fixture name');
  assert.equal(rows[0].customer_id,customer);
  pass('Flutter fields only; corrupt/foreign rows excluded; actionables first and ties deterministic');

  await role('authenticated',otherAdmin);
  assert.deepEqual((await inbox()).map(x=>x.id),[id(15)]);
  await role('authenticated',reviewer);
  let row = (await inbox()).find(x=>x.id===id(14));
  assert.equal(row.status,'awaiting_other_reviewer');
  await role('authenticated',reviewer2);
  row = (await inbox()).find(x=>x.id===id(14));
  assert.equal(row.status,'already_reviewed');
  pass('tenant separation and actor-specific suppression of self/double-review buttons');

  await role('authenticated',admin);
  await assert.rejects(c.query("select public.decide_credit_approval($1,'approved')",[id(13)]),{message:'credit_approval_expired'});
  await assert.rejects(c.query("update public.credit_approval_requests set status='approved' where id=$1",[id(13)]),{code:'42501'});
  pass('expired request is non-actionable in read RPC, denied by write RPC, and not directly writable');

  await role('owner');
  await c.query('begin');
  try {
    await c.query("update public.credit_approval_requests set created_at=now()-interval '24 hours' where id=$1",[id(11)]);
    await role('authenticated',admin);
    assert.equal((await inbox()).find(x=>x.id===id(11)).status,'expired');
  } finally {
    await c.query('rollback');
  }
  pass('exact 24-hour boundary is non-actionable with the database transaction clock');

  await role('owner');
  await c.query(`insert into public.credit_approval_requests
    (admin_id,customer_id,debt_amount,projected_balance,status,requested_by,created_at)
    select $1,$2,g,1000,'approved',$1,now()
    from generate_series(1,330) g`,[admin,customer]);
  await role('authenticated',admin);
  for (const [limit, n] of [[undefined,100],[null,100],[0,1],[1,1],[10000,300]]) {
    const found = await inbox(limit);
    assert.equal(found.length,n);
    assert.equal(found[0].id,id(12));
  }
  pass('default, null, low and high bounds keep ordered pagination predictable');
  if (process.env.VIP_TEST_POSTGREST_BIN) await verifyHttp(process.env.VIP_TEST_POSTGREST_BIN);
  console.log('INBOX GROUPS PASSED:',passes);
} finally {
  if (c) await c.end().catch(()=>{});
  if (server && server.exitCode === null) { server.kill('SIGTERM'); await exited.catch(()=>{}); }
  await rm(temp,{recursive:true,force:true});
}
