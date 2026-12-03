// Runs only against a fresh local disposable PostgreSQL cluster.
import assert from 'node:assert/strict';
import {execFileSync, spawn} from 'node:child_process';
import {randomBytes, randomInt} from 'node:crypto';
import {once} from 'node:events';
import {mkdtemp, readFile, rm, writeFile} from 'node:fs/promises';
import {createRequire} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {setTimeout as sleep} from 'node:timers/promises';

const bin = process.env.VIP_TEST_POSTGRES_BIN, pg = process.env.VIP_TEST_PG_MODULE;
if (!bin?.startsWith('/') || !pg?.startsWith('/')) throw Error('Set absolute VIP_TEST_POSTGRES_BIN and VIP_TEST_PG_MODULE');
const {Client} = createRequire(import.meta.url)(pg);
const temp = await mkdtemp(join(tmpdir(), 'vip-fx-rehearsal-'));
const data = join(temp, 'db'), pwfile = join(temp, 'password');
const user = 'vip_fx_' + randomBytes(8).toString('hex'), password = randomBytes(24).toString('hex');
const port = randomInt(25000, 61000);
let c, server, exited;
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
  c.on('notice', notice => console.log(notice.message));
  const identity = (await c.query("select host(inet_server_addr()) host, current_setting('data_directory') directory, current_setting('server_version_num') version")).rows[0];
  assert.equal(identity.host, '127.0.0.1');
  assert.equal(identity.directory, data);
  assert.equal(Math.floor(Number(identity.version)/10000),17);
  for (const file of [
    './synthetic_balance_foundation.fixture.sql',
    '../../../supabase/migrations/20261001210404_fix_effective_balance_general_payments_fallback.sql',
    './assert_effective_balance.fixture.sql',
  ]) {
    await c.query(await readFile(new URL(file,import.meta.url),'utf8'));
  }
  console.log('EFFECTIVE BALANCE CHECKS PASSED: 4');
} finally {
  if (c) await c.end().catch(()=>{});
  if (server?.exitCode === null) { server.kill('SIGTERM'); await exited.catch(()=>{}); }
  await rm(temp,{recursive:true,force:true});
}
