import test from 'node:test';
import assert from 'node:assert/strict';
import {setupBetting} from '../public/betting.mjs';
import {setupPicks} from '../public/picks.mjs';

const escape=value=>String(value??'').replace(/[&<>"']/g,char=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[char]));
const snapshot=(date='2026-11-13')=>({date,today:'2026-11-13',start_date:'2026-11-13',server_time:'2026-11-13T18:00:00Z',
  learning:{phase:'collecting',training_games:17,minimum_training_games:200,model_version:null},
  summary:{selections:0,settled:0,wins:0,losses:0,voids:0,profit_units:0,staked_units:0,yield:null,pending:0},games:[]});
function dom(t) {
  const elements=new Map();
  t.mock.method(globalThis,'setInterval',()=>0);
  const original=globalThis.document;
  t.after(()=>{if(original===undefined)delete globalThis.document;else globalThis.document=original;});
  globalThis.document={hidden:false,addEventListener(){},getElementById(id){
    if(!elements.has(id)) elements.set(id,{innerHTML:'',textContent:'',value:'',listeners:{},setAttribute(name,value){this[name]=value;},removeAttribute(name){delete this[name];},addEventListener(name,handler){this.listeners[name]=handler;}});
    return elements.get(id);
  }};
  return id=>document.getElementById(id);
}

test('warmup shows real progress and all-time paper accounting without inventing a selection',async t=>{
  const $=dom(t),ui=setupBetting({json:async()=>snapshot(),escape});
  await ui.refresh();
  assert.match($('betting-learning').innerHTML,/17 \/ 200 completed games with usable data/);
  assert.match($('betting-learning').innerHTML,/does not prove profitability/);
  assert.match($('betting-status').textContent,/No simulated bets/);
  assert.match($('betting-summary').innerHTML,/Not available yet/);
  assert.doesNotMatch($('betting-games').innerHTML,/paper stake/);
});

test('saved selections remain visible after tipoff, retain observed odds and escape source text',async t=>{
  const $=dom(t),data=snapshot('2026-11-12');
  data.learning.phase='evaluating';data.learning.model_version='<img src=x onerror=alert(1)>';
  data.games=[{game_id:'1',home:'<script>home</script>',away:'Away',tipoff:'2026-11-12T18:00:00Z',captured_at:'2026-11-12T17:00:00Z',
    decision:{action:'paper_candidate',side:'home',bookmaker:'Book <b>',odds:120,probability:.55,expected_return:.21,required_decimal_odds:1.9,stake:1,reason:'Saved <reason>'},settlement:{status:'won',profit_units:1.2}}];
  await setupBetting({json:async()=>data,escape}).refresh(data.date);
  assert.match($('betting-games').innerHTML,/saved \+120 at Book &lt;b&gt;/);
  assert.match($('betting-games').innerHTML,/Won · \+1.20 units/);
  assert.match($('betting-games').innerHTML,/price may no longer be available/);
  assert.doesNotMatch($('betting-games').innerHTML,/<script>|Saved <reason>/);
  assert.doesNotMatch($('betting-policy-details').innerHTML,/<img/);
  assert.match($('betting-policy-details').innerHTML,/&lt;img/);
});

test('archive changes clear other dates and stale responses cannot replace the chosen date',async t=>{
  const $=dom(t),pending=[];
  const ui=setupBetting({json:url=>new Promise(resolve=>pending.push({url,resolve})),escape});
  const first=ui.refresh('2026-11-12'),second=ui.refresh('2026-11-13');
  pending[1].resolve(snapshot());await second;
  pending[0].resolve(snapshot('2026-11-12'));await first;
  assert.match($('betting-status').textContent,/^2026-11-13/);
  assert.equal(pending[0].url,'/api/betting?date=2026-11-12');
  const unavailable=setupBetting({json:async()=>{throw new Error('Offline');},escape});
  await unavailable.refresh('2026-11-12');
  assert.equal($('betting-games').innerHTML,'');assert.match($('betting-status').textContent,/unavailable for this date/);
});

test('invalid server dates are rejected and a failed refresh preserves only matching saved records',async t=>{
  const $=dom(t);let response=snapshot();const ui=setupBetting({json:async()=>response,escape});
  await ui.refresh();const content=$('betting-learning').innerHTML;
  response={...snapshot(),server_time:'invalid'};await ui.refresh();
  assert.equal($('betting-learning').innerHTML,content);
  assert.match($('betting-status').textContent,/last loaded saved records/);
  await ui.refresh('2026-02-30');assert.equal($('betting-learning').innerHTML,'');
  response={...snapshot(),today:'2026-11-14'};await ui.refresh();
  assert.equal($('betting-games').innerHTML,'');assert.match($('betting-status').textContent,/unavailable/);
});

test('Picks date controls use the betting API and raw comparisons refresh independently on failure',async t=>{
  const $=dom(t),calls=[];
  const ui=setupPicks({escape,json:async url=>{calls.push(url);if(url==='/api/betting')return snapshot();throw new Error('Unavailable');}});
  await ui.refresh();assert.equal($('picks-date').value,'2026-11-13');assert.equal($('picks-date').max,'2026-11-13');
  assert.ok(calls.includes('/api/moneylines'));assert.ok(!calls.some(url=>url.startsWith('/api/picks')));
  const failing=setupPicks({escape,json:async url=>{calls.push(url);throw new Error('Offline');}});
  calls.length=0;await failing.refresh();assert.deepEqual(calls.sort(),['/api/betting','/api/moneylines']);
  assert.equal($('picks-date').disabled,false);
});
