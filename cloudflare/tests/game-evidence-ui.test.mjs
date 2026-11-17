import test from 'node:test';
import assert from 'node:assert/strict';
import {evidenceHTML,historyHTML} from '../public/game-evidence.mjs';
const escape=value=>String(value).replaceAll('<','&lt;');
test('saved game explanation labels missing historical coverage and source-reported close separately',()=>{
 const data={checkpoints:[{selected:true,family:'darko',target:'score',home:110,away:100,margin:10,total:210,issued:'2026-11-10T20:00:00Z',horizon:'early',components:{home:[{label:'Base',value:100},{label:'Offense',value:10}],away:[],margin:[],total:[]},minute_assumptions:[{name:'<Player>'}]}],markets:{pregame:[],closing:{bookmaker:'DraftKings',home_moneyline:-120,away_moneyline:110,kind:'source_reported_close',source_retrieved_at:'2026-11-11T04:00:00Z'}},availability:{reason:'Historical injury-report coverage was not retained.'}};
 const html=evidenceHTML(data,escape);assert.match(html,/110.00/);assert.match(html,/&lt;Player>/);assert.doesNotMatch(html,/<Player>/);assert.match(html,/Source-reported closing reference/);assert.match(html,/Historical injury-report coverage/);
});

test('history compares same-model targets only, marks grading selection and discloses retained checkpoints',()=>{
 const base={family:'darko',target:'win',model_id:'a',deployment_id:'a:1',issued:'2026-11-10T18:00:00Z',probability:.6,source_times:{ratings_as_of:'2026-11-10T17:00:00Z'}};
 const data={checkpoints:[{...base,selected:false},{...base,issued:'2026-11-10T21:00:00Z',probability:.7,selected:true,source_times:{ratings_as_of:'2026-11-10T20:00:00Z'}},{...base,family:'team',model_id:'b',probability:.3}]};
 const html=historyHTML(data,escape);assert.match(html,/\+10.0 percentage points/);assert.match(html,/Used for Archive grading/);assert.match(html,/not a complete history/);assert.match(html,/Source timestamps changed: ratings as of/);assert.doesNotMatch(html,/-40.0 percentage points/);
 data.checkpoints[1].model_id='changed';assert.match(historyHTML(data,escape),/Model version changed/);assert.doesNotMatch(historyHTML(data,escape),/\+10.0 percentage points/);
 assert.match(historyHTML({checkpoints:[]},escape),/No early or final-two-hour checkpoints/);
});
