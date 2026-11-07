import test from 'node:test';
import assert from 'node:assert/strict';
import {verifyRefreshIdentity,validRatingSnapshot} from '../src/darko-refresh.mjs';
import worker from '../src/worker.mjs';

const now=Date.now(),seconds=Math.floor(now/1000);
const pair=await crypto.subtle.generateKey({name:'RSASSA-PKCS1-v1_5',hash:'SHA-256',modulusLength:2048,publicExponent:new Uint8Array([1,0,1])},true,['sign','verify']);
const jwk={...await crypto.subtle.exportKey('jwk',pair.publicKey),kid:'fixture-key',use:'sig',alg:'RS256'};
const encode=value=>Buffer.from(typeof value==='string'?value:JSON.stringify(value)).toString('base64url');
const claims={iss:'https://token.actions.githubusercontent.com',aud:'https://nbapredictions.happybuddha1008.workers.dev/api/automation/darko',
  repository:'nanu731/nba-match-predictor',repository_id:'1445846373',repository_owner_id:'173501164',ref:'refs/heads/main',
  workflow_ref:'nanu731/nba-match-predictor/.github/workflows/darko-refresh.yml@refs/heads/main',event_name:'workflow_dispatch',iat:seconds,nbf:seconds,exp:seconds+300};
async function request(value=claims,key=pair.privateKey) {
  const message=encode({alg:'RS256',kid:'fixture-key'})+'.'+encode(value);
  const signature=await crypto.subtle.sign('RSASSA-PKCS1-v1_5',key,new TextEncoder().encode(message));
  return new Request('https://predictor.test/api/automation/darko',{headers:{Authorization:'Bearer '+message+'.'+Buffer.from(signature).toString('base64url')}});
}
const fetcher=async()=>Response.json({keys:[jwk]});

test('only the main repository workflow and a valid GitHub signature authorize automation',async()=>{
  assert.equal(await verifyRefreshIdentity(await request(),now,fetcher),true);
  for(const overrides of [{repository_id:'1'},{ref:'refs/heads/other'},{event_name:'pull_request'},
    {workflow_ref:'nanu731/nba-match-predictor/.github/workflows/other.yml@refs/heads/main'},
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
