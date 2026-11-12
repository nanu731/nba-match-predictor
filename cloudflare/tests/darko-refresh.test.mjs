import test from 'node:test';
import assert from 'node:assert/strict';
import {verifyRefreshIdentity,validRatingSnapshot,consumeRefreshToken} from '../src/darko-refresh.mjs';
import worker from '../src/worker.mjs';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';

const now=Date.now(),seconds=Math.floor(now/1000);
const pair=await crypto.subtle.generateKey({name:'RSASSA-PKCS1-v1_5',hash:'SHA-256',modulusLength:2048,publicExponent:new Uint8Array([1,0,1])},true,['sign','verify']);
const jwk={...await crypto.subtle.exportKey('jwk',pair.publicKey),kid:'fixture-key',use:'sig',alg:'RS256'};
const encode=value=>Buffer.from(typeof value==='string'?value:JSON.stringify(value)).toString('base64url');
const claims={iss:'https://token.actions.githubusercontent.com',aud:'https://nbapredictions.happybuddha1008.workers.dev/api/automation/darko',
  repository:'nanu731/nba-match-predictor',repository_id:'1445846373',repository_owner_id:'173501164',ref:'refs/heads/main',
  jti:'fixture-token-1',workflow_ref:'nanu731/nba-match-predictor/.github/workflows/darko-refresh.yml@refs/heads/main',event_name:'workflow_dispatch',iat:seconds,nbf:seconds,exp:seconds+300};
async function request(value=claims,key=pair.privateKey) {
  const message=encode({alg:'RS256',kid:'fixture-key'})+'.'+encode(value);
  const signature=await crypto.subtle.sign('RSASSA-PKCS1-v1_5',key,new TextEncoder().encode(message));
  return new Request('https://predictor.test/api/automation/darko',{headers:{Authorization:'Bearer '+message+'.'+Buffer.from(signature).toString('base64url')}});
}
const fetcher=async()=>Response.json({keys:[jwk]});

test('only the main repository workflow and a valid GitHub signature authorize automation',async()=>{
  assert.equal(await verifyRefreshIdentity(await request(),now,fetcher),true);
  for(const overrides of [{jti:undefined},{jti:''},{repository_id:'1'},{ref:'refs/heads/other'},{event_name:'pull_request'},
    {jti:'fixture-token-1',workflow_ref:'nanu731/nba-match-predictor/.github/workflows/other.yml@refs/heads/main'},
    {aud:'other'},{exp:seconds-1},{iat:seconds-900},{iss:'https://other.test'}])
    assert.equal(await verifyRefreshIdentity(await request({...claims,...overrides}),now,fetcher),false);
  const unsigned=await request();
  const parts=unsigned.headers.get('Authorization').split('.');
  const signature=Buffer.from(parts[2],'base64url');
  signature[0]^=1;
  parts[2]=signature.toString('base64url');
  const token=parts.join('.');
  assert.equal(await verifyRefreshIdentity(new Request(unsigned.url,{headers:{Authorization:token}}),now,fetcher),false);
});

test('private ratings require complete identities, finite values and a dated source',()=>{
  assert.equal(validRatingSnapshot(null,now),false);
  assert.equal(validRatingSnapshot({source:'DARKO',ratings_through:'2999-01-01',players:[]},now),false);
});

test('public requests cannot read or write the private rating cache',async()=>{
  for(const method of ['GET','POST']) {
    const response=await worker.fetch(new Request('https://predictor.test/api/automation/darko',{method}),{});
    assert.equal(response.status,401);
  }
});

function memory(t) {
  const raw=new DatabaseSync(':memory:');raw.exec(readFileSync(new URL('../migrations/0001_initial.sql',import.meta.url),'utf8'));t.after(()=>raw.close());
  return {raw,prepare(sql){const statement=raw.prepare(sql);const bound=args=>({bind:(...values)=>bound(values),first:async()=>statement.get(...args)??null,
    run:async()=>({meta:{changes:Number(statement.run(...args).changes)}})});return bound([]);}};
}

test('publication authorization is single use by verified token ID, even for distinct JWT encodings',async t=>{
  const db=memory(t),first=await request({...claims,jti:'one-publication'}),sameId=await request({...claims,jti:'one-publication',iat:seconds+1});
  assert.equal(await verifyRefreshIdentity(first,now,fetcher),true);
  assert.equal(await verifyRefreshIdentity(sameId,now,fetcher),true);
  assert.equal(await consumeRefreshToken(db,first,now),true);
  assert.equal(await consumeRefreshToken(db,sameId,now),false);
  const stored=db.raw.prepare('SELECT payload FROM cache').get().payload;
  assert.ok(!stored.includes(first.headers.get('Authorization')),'the bearer token is not stored');
  const next=await request({...claims,jti:'concurrent-publication'});
  const results=await Promise.all([consumeRefreshToken(db,next,now),consumeRefreshToken(db,next,now)]);
  assert.deepEqual(results.sort(),[false,true]);
});

test('nonce cleanup touches only expired authorization markers and the database clock rejects expired grants',async t=>{
  const db=memory(t);
  db.raw.prepare('INSERT INTO cache(key,payload) VALUES(?,?)').run('refresh-used:expired',JSON.stringify({expires_at:Date.now()-60000}));
  db.raw.prepare('INSERT INTO cache(key,payload) VALUES(?,?)').run('darko-ratings','{"preserve":true}');
  await consumeRefreshToken(db,await request({...claims,jti:'cleanup'}),now);
  assert.equal(db.raw.prepare('SELECT payload FROM cache WHERE key=?').get('refresh-used:expired'),undefined);
  assert.equal(db.raw.prepare('SELECT payload FROM cache WHERE key=?').get('darko-ratings').payload,'{"preserve":true}');
  const expired=await request({...claims,jti:'expired',exp:seconds-1});
  assert.equal(await consumeRefreshToken(db,expired,now-60000),false,'database clock closes a stale-authentication race');
});

test('invalid JSON does not consume authorization and repeated POST tokens cannot reach publication twice',async t=>{
  const db=memory(t),signed=await request({...claims,jti:'post-boundary'});
  const post=body=>new Request(signed,{method:'POST',headers:{Authorization:signed.headers.get('Authorization'),'Content-Type':'application/json'},body});
  assert.equal((await worker.fetch(post('{bad'),{DB:db})).status,400);
  assert.equal(db.raw.prepare('SELECT count(*) AS n FROM cache').get().n,0);
  const first=await worker.fetch(post('{}'),{DB:db});
  assert.equal(first.status,409);assert.match((await first.json()).error,/Refresh rejected/);
  const second=await worker.fetch(post('{}'),{DB:db});
  assert.equal(second.status,409);assert.match((await second.json()).error,/already used/);
});

test('unknown signing-key IDs cannot force repeated JWKS network fetches inside the cooldown',async()=>{
  const signed=await request({...claims,jti:'unknown-key'});
  const token=signed.headers.get('Authorization').slice(7).split('.');token[0]=encode({alg:'RS256',kid:'unknown-key'});
  let calls=0;
  const result=await verifyRefreshIdentity(new Request(signed.url,{headers:{Authorization:'Bearer '+token.join('.')}}),now,async()=>{calls++;return Response.json({keys:[jwk]});});
  assert.equal(result,false);assert.equal(calls,0);
});


test('failed signing-key refreshes and concurrent misses share the attempt cooldown',async()=>{
  const signed=await request({...claims,jti:'failed-key-refresh'});
  const parts=signed.headers.get('Authorization').slice(7).split('.');parts[0]=encode({alg:'RS256',kid:'missing-after-cooldown'});
  const req=new Request(signed.url,{headers:{Authorization:'Bearer '+parts.join('.')}});
  let calls=0;const unavailable=async()=>{calls++;throw new Error('Synthetic JWKS outage');};
  assert.deepEqual(await Promise.all([verifyRefreshIdentity(req,now+61000,unavailable),verifyRefreshIdentity(req,now+61000,unavailable)]),[false,false]);
  assert.equal(await verifyRefreshIdentity(req,now+62000,unavailable),false);
  assert.equal(calls,1,'failed and in-flight fetches cannot create a repeated-fetch loop');
});


test('internal errors cannot impersonate safe upload errors to expose database details',async()=>{
  const signed=await request({...claims,jti:'internal-error'});
  const post=new Request(signed,{method:'POST',headers:{Authorization:signed.headers.get('Authorization'),'Content-Type':'application/json'},body:'{}'});
  const result=await worker.fetch(post,{DB:{prepare(){throw Object.assign(new Error('synthetic-private-database-detail'),{status:400});}}});
  assert.equal(result.status,409);assert.ok(!(await result.text()).includes('synthetic-private-database-detail'));
});


test('rating cache preserves explicit unprojected MPG without accepting malformed workloads',()=>{
  const snapshot={source:'DARKO',ratings_through:new Date(now-86400000).toISOString().slice(0,10),
    acquired_at:new Date(now-1000).toISOString(),sha256:'a'.repeat(64),players:Array.from({length:300},(_,i)=>({
      player_id:String(i+1),name:'Player '+i,team:'Boston Celtics',offense:1,defense:0,mpg:30,pace:100}))};
  snapshot.players[0].mpg=null;
  assert.equal(validRatingSnapshot(JSON.parse(JSON.stringify(snapshot)),now),true);
  for(const mpg of [undefined,'—','',NaN,Infinity,-1,49]) {
    snapshot.players[0].mpg=mpg;assert.equal(validRatingSnapshot(snapshot,now),false);
  }
});

test('optional failures after publication return warnings without undoing DARKO',async t=>{
  const db=memory(t),stamp=new Date().toISOString();
  const date=new Date().toLocaleDateString('en-CA',{timeZone:'America/New_York'});
  const scheduled={game_id:'123',home_id:'1',away_id:'2',game_date:date,status:'STATUS_SCHEDULED',completed:false,
    season_type:2,cup_final:false,neutral_site:false,tipoff_utc:new Date(Date.now()+3600000).toISOString()};
  db.raw.prepare('INSERT INTO cache(key,payload,retrieved_at) VALUES(?,?,?)').run(`schedule:${date}`,JSON.stringify([scheduled]),stamp);
  const players=Array.from({length:300},(_,i)=>({player_id:String(i+1),name:`Fixture ${i}`,team:'Fixture',offense:0,defense:0,mpg:24,pace:100}));
  const rotation=start=>players.slice(start,start+6).map(p=>({...p,minutes:40}));
  const input={source:'DARKO',date,ratings_through:date,ratings_as_of:`${date}T00:00:00Z`,rotation_as_of:stamp,
    rating_snapshot:{source:'DARKO',ratings_through:date,acquired_at:stamp,sha256:'a'.repeat(64),players},
    games:[{game_id:'123',home_id:'1',away_id:'2',possessions:100,home:rotation(0),away:rotation(6)}]};
  const faulty={prepare(sql){const statement=db.prepare(sql);return {...statement,bind(...args){
    if(args.includes('states')) throw new Error('Optional state read failed');
    return statement.bind(...args);
  }};}};
  const signed=await request({...claims,jti:'publication-warning-fixture'});
  const result=await worker.fetch(new Request(signed.url,{method:'POST',headers:{Authorization:signed.headers.get('Authorization'),'Content-Type':'application/json'},body:JSON.stringify(input)}),{DB:faulty});
  assert.equal(result.status,200);
  const body=await result.json();assert.equal(body.prepared,1);assert.ok(body.warnings.includes('archive'));
  assert.equal(JSON.parse(db.raw.prepare('SELECT payload FROM cache WHERE key=?').get(`darko:${date}`).payload).games.length,1);
});
