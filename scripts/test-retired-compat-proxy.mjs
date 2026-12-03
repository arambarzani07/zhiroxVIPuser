import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import assert from 'node:assert/strict';

for (const route of ['xx', 'xy']) {
  const source = await readFile(new URL('../functions/' + route + '/api/v1/[[path]].js', import.meta.url), 'utf8');
  const { onRequest } = await import('data:text/javascript;base64,' + Buffer.from(source).toString('base64'));
  for (const method of ['GET', 'HEAD', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS']) {
    test(route + ' ' + method + ' is closed without touching credentials or upstream', async () => {
      const originalFetch = globalThis.fetch;
      let fetchCalls = 0;
      globalThis.fetch = () => { fetchCalls++; throw new Error('unexpected upstream network call'); };
      try {
        const request = new Proxy({ method }, { get(target, name) {
          assert.equal(name, 'method', 'must not read credentials, URL, or body');
          return target.method;
        }});
        const response = await onRequest({ request });
        assert.equal(fetchCalls, 0);
        assert.equal(response.status, 503);
        assert.equal(response.headers.get('cache-control'), 'no-store');
        assert.equal(response.headers.get('location'), null);
        if (method === 'HEAD') return assert.equal(await response.text(), '');
        const payload = await response.json();
        assert.equal(payload.success, false);
        assert.equal(payload.error, 'zhirox_gateway_unavailable');
      } finally {
        globalThis.fetch = originalFetch;
      }
    });
  }
}
