import test from 'node:test';
import assert from 'node:assert/strict';
import {selectForecast} from '../public/forecast.mjs';
import {fetchSchedule} from '../src/feeds.mjs';

test('Today backup preserves model identity and never bypasses shared freshness or tipoff',()=>{
  const now=Date.now(),team={available:true,probability:.6},darko={available:true,probability:.7,valid_until:now+1000};
  const row={status:'STATUS_SCHEDULED',completed:false,tipoff_utc:new Date(now+2000).toISOString(),prediction:team,darko_prediction:darko};
  const slate={team_valid_until:now+1500,schedule:{stale:false,retrieved_at:new Date(now).toISOString()}};
  assert.equal(selectForecast(row,slate,'darko',now).result,darko);
  const backup=selectForecast(row,slate,'darko',now+1100);
  assert.equal(backup.result,team);assert.equal(backup.model,'team');assert.equal(backup.fallback,true);
  assert.equal(selectForecast(row,slate,'team',now).fallback,false);
  assert.equal(selectForecast(row,slate,'darko',now+1600),null);
  assert.equal(selectForecast(row,slate,'darko',now+2000),null);
  assert.equal(selectForecast(row,{...slate,schedule:{...slate.schedule,stale:true}},'darko',now),null);
  assert.equal(selectForecast({...row,completed:true},slate,'darko',now),null);
  assert.equal(selectForecast(row,{...slate,team_valid_until:null},'team',now),null);
  assert.equal(row.prediction.probability,.6);
});

test('public feed requests retry one transient failure but never retry authorization or malformed data',async()=>{
  for(const first of [()=>{throw new TypeError('network');},()=>({ok:false,status:503})]) {
    let calls=0;
    assert.deepEqual(await fetchSchedule('2026-11-12',{fetcher:async()=>++calls===1?first():Response.json({events:[]})}),[]);
    assert.equal(calls,2);
  }
  for(const result of [()=>({ok:false,status:401}),()=>Response.json({invalid:true})]) {
    let calls=0;
    await assert.rejects(fetchSchedule('2026-11-12',{fetcher:async()=>{calls++;return result();}}));
    assert.equal(calls,1);
  }
});
