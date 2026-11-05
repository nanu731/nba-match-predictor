import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import test from 'node:test';
import {predictMatchup} from '../src/model.mjs';
import {addDays,compareWithRest,modelKey,parseRestOverride} from '../src/service.mjs';
import worker from '../src/worker.mjs';

const bundle=JSON.parse(await readFile(new URL('../model.json',import.meta.url)));
const fixtures=JSON.parse(await readFile(new URL('./model-fixtures.json',import.meta.url)));
const fixture=fixtures.cases.find(row=>row.name==='score-current-season-eligible');
const {home,away,date}=fixture.request;
const compare=(overrides={},state=fixture.state)=>compareWithRest(bundle,state,home,away,date,overrides);
const close=(actual,expected,message)=>assert.ok(Number.isFinite(actual)&&Math.abs(actual-expected)<1e-9,`${message}: ${actual} != ${expected}`);
const logit=probability=>Math.log(probability/(1-probability));
const winRest=bundle.win.coefficients[3]/bundle.win.scale[3]/7;
const winB2B=bundle.win.coefficients[4]/bundle.win.scale[4];
const scoreRest=bundle.score.margin_coefficients[3]/bundle.score.difference_scale[3]/7;
const scoreB2B=bundle.score.margin_coefficients[4]/bundle.score.difference_scale[4];

test('rest parser accepts only omitted values and exact strings 1 through 7',()=>{
  assert.equal(parseRestOverride(null),null);
  assert.equal(parseRestOverride(undefined),null);
  for(let day=1;day<=7;day++) assert.equal(parseRestOverride(String(day)),day);
  for(const raw of ['', '0','8','-1','1.5','01','1.0','1e0',' 1','1 ','+1','NaN','Infinity','true',0,1,NaN,Infinity,false,[],{}])
    assert.throws(()=>parseRestOverride(raw),/Choose /,`reject ${String(raw)}`);
});

test('comparison defaults exactly match fixed inference and expose recorded rest',()=>{
  const original=predictMatchup(bundle,fixture.state,home,away,date,false);
  const result=compare();
  assert.equal(original.available,true);assert.equal(original.score.available,true);
  assert.deepEqual(result.prediction,original);
  assert.deepEqual(result.baseline,original);
  assert.equal(result.custom_rest,false);
  assert.deepEqual(result.rest,{
    home:{recorded_days:1,known:true,days:1,back_to_back:true,overridden:false},
    away:{recorded_days:2,known:true,days:2,back_to_back:false,overridden:false}
  });
  assert.deepEqual(compare({home:null,away:null}),result);
  const explicit=compare({home:1,away:2});
  assert.deepEqual(explicit.prediction,original);
  assert.equal(explicit.custom_rest,true);
  assert.equal(explicit.rest.home.overridden,true);
  assert.equal(explicit.rest.away.overridden,true);
});

test('one to two days removes the linked back-to-back effect with the fitted signs',()=>{
  const before=compare({home:1,away:2}).prediction;
  const homeRested=compare({home:2,away:2});
  assert.equal(homeRested.rest.home.back_to_back,false);
  close(logit(homeRested.prediction.probability)-logit(before.probability),winRest-winB2B,'home logit change');
  close(homeRested.prediction.score.margin-before.score.margin,scoreRest-scoreB2B,'home margin change');
  assert.ok(homeRested.prediction.probability>before.probability);
  assert.ok(homeRested.prediction.score.margin>before.score.margin);
  const awayBefore=compare({home:2,away:1}).prediction;
  const awayRested=compare({home:2,away:2}).prediction;
  close(logit(awayRested.probability)-logit(awayBefore.probability),-winRest+winB2B,'away logit change');
  close(awayRested.score.margin-awayBefore.score.margin,-scoreRest+scoreB2B,'away margin change');
  assert.ok(awayRested.probability<awayBefore.probability);
  assert.ok(awayRested.score.margin<awayBefore.score.margin);
});

test('ordinary two to three day change preserves the small opposite score slope',()=>{
  const before=compare({home:2,away:2}).prediction;
  const after=compare({home:3,away:2}).prediction;
  close(logit(after.probability)-logit(before.probability),winRest,'ordinary rest logit change');
  close(after.score.margin-before.score.margin,scoreRest,'ordinary rest score change');
  assert.ok(after.probability>before.probability);
  assert.ok(after.score.margin<before.score.margin);
  assert.ok(Math.abs(after.score.margin-before.score.margin)<.01);
});

test('rest override leaves every other feature, scoring total and cached snapshot unchanged',()=>{
  const savedState=structuredClone(fixture.state),savedBundle=structuredClone(bundle);
  const result=compare({home:7,away:1});
  assert.deepEqual(fixture.state,savedState);
  assert.deepEqual(bundle,savedBundle);
  assert.deepEqual(result.baseline,compare().prediction);
  for(const [key,value] of Object.entries(result.baseline.features)) {
    if(!['rest_diff','b2b_diff'].includes(key)) assert.deepEqual(result.prediction.features[key],value,key);
  }
  close(result.prediction.features.rest_diff,6/7,'rest difference');
  assert.equal(result.prediction.features.b2b_diff,-1);
  close(result.prediction.score.total,result.baseline.score.total,'unchanged score total');
  close(result.prediction.score.home_points-result.baseline.score.home_points,
    -(result.prediction.score.away_points-result.baseline.score.away_points),'points redistribute within the same total');
});

test('equal derived differences give equal predictions but equal increments can cross a back-to-back threshold',()=>{
  assert.deepEqual(compare({home:2,away:3}).prediction,compare({home:3,away:4}).prediction);
  assert.deepEqual(compare({home:1,away:1}).prediction,compare({home:7,away:7}).prediction);
  const threshold=compare({home:1,away:2}).prediction;
  const incremented=compare({home:2,away:3}).prediction;
  assert.equal(threshold.features.rest_diff,incremented.features.rest_diff);
  assert.notEqual(threshold.features.b2b_diff,incremented.features.b2b_diff);
  close(logit(incremented.probability)-logit(threshold.probability),-winB2B,'equal increments remove only B2B difference');
  close(incremented.score.margin-threshold.score.margin,-scoreB2B,'equal increments score change');
});

test('long gaps cap at seven and unknown history retains an explicit fallback distinction',()=>{
  const state=structuredClone(fixture.state),day=Date.parse(`${date}T00:00:00Z`)/86400000;
  state.teams[home].last_day=day-30;
  state.teams[away].last_day=null;
  const saved=structuredClone(state),result=compare({},state);
  assert.deepEqual(result.prediction,predictMatchup(bundle,state,home,away,date,false));
  assert.deepEqual(result.rest.home,{recorded_days:7,known:true,days:7,back_to_back:false,overridden:false});
  assert.deepEqual(result.rest.away,{recorded_days:7,known:false,days:7,back_to_back:false,overridden:false});
  const overridden=compare({away:1},state);
  assert.deepEqual(overridden.rest.away,{recorded_days:7,known:false,days:1,back_to_back:true,overridden:true});
  assert.deepEqual(state,saved);
});

test('direct comparison rejects invalid day overrides without mutating history',()=>{
  const saved=structuredClone(fixture.state);
  for(const invalid of [0,8,-1,NaN,Infinity,1.5,'1','',false,[],{}]) {
    for(const side of ['home','away']) assert.throws(()=>compare({[side]:invalid}),/Choose /);
  }
  assert.deepEqual(fixture.state,saved);
});

function apiEnvironment(stamp) {
  const states={date,model_key:modelKey(bundle),today:structuredClone(fixture.state),future:structuredClone(fixture.state),
    source_times:{standings:stamp,results:stamp}};
  const row={key:'states',payload:JSON.stringify(states),retrieved_at:stamp,attempted_at:stamp,error:null};
  const queries=[];
  const DB={prepare(sql){
    queries.push(sql);
    assert.match(sql,/^SELECT \* FROM cache WHERE key=\?$/,'comparison must only read the state cache');
    return {bind(key){assert.equal(key,'states');return {first:async()=>structuredClone(row),run(){throw new Error('Comparison attempted a database write.');}};}};
  }};
  return {env:{DB,ASSETS:{fetch(){throw new Error('Unexpected asset request.');}}},queries,row};
}
const apiRequest=query=>new Request(`https://example.test/api/compare?home=${home}&away=${away}&date=${date}${query}`);

test('Compare API defaults and overrides expose baseline and metadata using read-only cached history',async t=>{
  const now=Date.parse(`${date}T16:00:00Z`);
  t.mock.method(Date,'now',()=>now);
  t.mock.method(globalThis,'fetch',()=>{throw new Error('Comparison must not fetch live data.');});
  const {env,queries,row}=apiEnvironment(new Date(now).toISOString()),saved=structuredClone(row);
  for(const [query,overrides] of [['',{}],['&home_rest=2&away_rest=1',{home:2,away:1}]]) {
    const response=await worker.fetch(apiRequest(query),env);
    assert.equal(response.status,200);
    const actual=await response.json(),expected=compare(overrides);
    for(const key of ['prediction','baseline','rest','custom_rest']) assert.deepEqual(actual[key],expected[key],key);
  }
  assert.equal(queries.length,2);
  assert.deepEqual(row,saved);
});

test('Compare API keeps freshness gates and rejects malformed, duplicate and independent B2B controls',async t=>{
  const now=Date.parse(`${date}T16:00:00Z`);
  t.mock.method(Date,'now',()=>now);
  t.mock.method(console,'error',()=>{});
  const stale=apiEnvironment(new Date(now-1200001).toISOString());
  assert.equal((await worker.fetch(apiRequest('&home_rest=2&away_rest=1'),stale.env)).status,503);
  const {env}=apiEnvironment(new Date(now).toISOString());
  for(const query of ['&home_rest=0','&away_rest=8','&home_rest=NaN','&away_rest=1.5','&home_rest=01','&home_rest=',
    '&home_rest=1&home_rest=2','&away_rest=2&away_rest=2','&home_b2b=1','&away_b2b=0']) {
    const response=await worker.fetch(apiRequest(query),env);
    assert.equal(response.status,400,query);
    assert.match((await response.json()).error,/Choose /);
  }
  const future=await worker.fetch(new Request(`https://example.test/api/compare?home=${home}&away=${away}&date=${addDays(date,1)}&home_rest=2`),env);
  assert.equal(future.status,200,'fresh future comparison remains available');
});
