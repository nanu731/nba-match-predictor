import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import worker from '../src/worker.mjs';
import {SECURITY_HEADERS,requestGuard,readRefreshBody} from '../src/security.mjs';
import {safePickSource} from '../public/picks.mjs';

const noDatabase={DB:new Proxy({},{get(){throw new Error('Rejected requests must not access the database.');}})};
const request=(path,options={})=>new Request(`https://predictor.test${path}`,options);

test('public routes reject visitor writes before any database access',async()=>{
  for(const path of ['/api/moneylines','/api/today','/api/context','/api/archive','/api/vegas','/api/upsets','/api/picks','/api/model','/api/health','/api/compare'])
    for(const method of ['POST','PUT','PATCH','DELETE']) {
      const response=await worker.fetch(request(path,{method}),noDatabase);
      assert.equal(response.status,405);assert.equal(response.headers.get('Allow'),'GET');
    }
  const unknown=await worker.fetch(request('/api/sql?query=SELECT%20*%20FROM%20cache'),noDatabase);
  assert.equal(unknown.status,404);
  const privateCache=await worker.fetch(request('/api/automation/darko'),noDatabase);
  assert.equal(privateCache.status,401);
});

test('parameter pollution, unsupported parameters and oversized URLs fail before queries',async()=>{
  for(const path of ['/api/picks?date=2026-11-08&date=2026-11-09','/api/archive?month=2026-11&month=2026-10',
    '/api/compare?home=1&home=2&away=3&date=2026-11-08','/api/model?table=cache'])
    assert.equal((await worker.fetch(request(path),noDatabase)).status,400);
  assert.equal((await worker.fetch(request('/api/model?x='+'a'.repeat(2100)),noDatabase)).status,414);
  const injection="1' OR 1=1 --";
  const response=await worker.fetch(request('/api/compare?'+new URLSearchParams({home:injection,away:'2',date:'2026-11-08'})),noDatabase);
  assert.equal(response.status,400);assert.ok(!(await response.text()).includes(injection));
});

test('success and error APIs carry browser protections without permissive CORS',async()=>{
  const staticHeaders=readFileSync(new URL('../public/_headers',import.meta.url),'utf8');
  for(const path of ['/api/model','/api/unknown','/api/automation/darko']) {
    const response=await worker.fetch(request(path),noDatabase);
    for(const [name,value] of Object.entries(SECURITY_HEADERS)) {
      assert.equal(response.headers.get(name),value);assert.ok(staticHeaders.includes(`${name}: ${value}`));
    }
    assert.equal(response.headers.get('Cache-Control'),'no-store');
    assert.match(response.headers.get('Content-Security-Policy'),/default-src 'none'/);
    assert.equal(response.headers.get('Access-Control-Allow-Origin'),null);
    assert.match(response.headers.get('Content-Type'),/^application\/json/);
  }
  assert.match(staticHeaders,/; img-src 'self';/);
  assert.match(staticHeaders,/script-src 'self'/);assert.match(staticHeaders,/form-action 'none'/);
});

test('bounded per-isolate throttling returns Retry-After and resets after its window',()=>{
  const now=Date.now(),req=request('/api/model',{headers:{'CF-Connecting-IP':'198.51.100.21'}}),url=new URL(req.url);
  for(let n=0;n<180;n++) assert.equal(requestGuard(req,url,now),null);
  const blocked=requestGuard(req,url,now);assert.equal(blocked.status,429);assert.equal(blocked.headers['Retry-After'],'60');
  assert.equal(requestGuard(req,url,now+60000),null);
  const automation=request('/api/automation/darko',{headers:{'CF-Connecting-IP':'198.51.100.21'}});
  for(let n=0;n<20;n++) assert.equal(requestGuard(automation,new URL(automation.url),now),null);
  assert.equal(requestGuard(automation,new URL(automation.url),now).status,429);
});

const jsonRequest=(body,headers={})=>request('/api/automation/darko',{method:'POST',body,headers:{'Content-Type':'application/json',...headers}});
test('refresh parser rejects wrong types, malformed objects, excessive bytes and slow streams',async()=>{
  assert.deepEqual(await readRefreshBody(jsonRequest('{"date":"2026-11-08"}')), {date:'2026-11-08'});
  await assert.rejects(readRefreshBody(jsonRequest('{}',{'Content-Type':'text/plain'})),error=>error.status===415);
  for(const value of ['{broken','null','[]','42']) await assert.rejects(readRefreshBody(jsonRequest(value)),error=>error.status===400);
  await assert.rejects(readRefreshBody(jsonRequest('{}',{'Content-Length':'524289'})),error=>error.status===413);
  await assert.rejects(readRefreshBody(jsonRequest('a'.repeat(1025)),{maxBytes:1024}),error=>error.status===413);
  await assert.rejects(readRefreshBody(jsonRequest('{}',{'Content-Length':'-1'})),error=>error.status===400);
  await assert.rejects(readRefreshBody(jsonRequest('a'.repeat(1025),{'Content-Length':'2'}),{maxBytes:1024}),error=>error.status===413);
  const invalidUtf8=request('/api/automation/darko',{method:'POST',body:new Uint8Array([0xff]),headers:{'Content-Type':'application/json'}});
  await assert.rejects(readRefreshBody(invalidUtf8),error=>error.status===400);
  const stream=new ReadableStream({start(controller){controller.enqueue(new TextEncoder().encode('{'));}});
  const slow=request('/api/automation/darko',{method:'POST',body:stream,duplex:'half',headers:{'Content-Type':'application/json'}});
  await assert.rejects(readRefreshBody(slow,{timeoutMs:5}),error=>error.status===408);
});

test('Picks links allow only the expected HTTPS source paths, including hostile stored values',()=>{
  assert.equal(safePickSource('https://www.espn.com/nba/game/_/gameId/123'),true);
  assert.equal(safePickSource('https://www.fanduel.com/research/nba-predictions-odds-11-8-2026'),true);
  for(const value of ['javascript:alert(1)','https://www.espn.com.evil.test/nba/game/_/gameId/123',
    'https://user:secret@www.espn.com/nba/game/_/gameId/123','http://www.espn.com/nba/game/_/gameId/123',
    'https://www.espn.com/nba/game/_/gameId/123?redirect=evil',null]) assert.equal(safePickSource(value),false);
});
