import test from 'node:test';
import assert from 'node:assert/strict';
import {evidenceHTML} from '../public/game-evidence.mjs';
const escape=value=>String(value).replaceAll('<','&lt;');
test('saved game explanation labels missing historical coverage and source-reported close separately',()=>{
 const data={checkpoints:[{selected:true,family:'darko',target:'score',issued:'2026-11-10T20:00:00Z',horizon:'early',components:{home:[{label:'Base',value:100},{label:'Offense',value:10}],away:[],margin:[],total:[]},minute_assumptions:[{name:'<Player>'}]}],markets:{pregame:[],closing:{bookmaker:'DraftKings',home_moneyline:-120,away_moneyline:110,kind:'source_reported_close',source_retrieved_at:'2026-11-11T04:00:00Z'}},availability:{reason:'Historical injury-report coverage was not retained.'}};
 const html=evidenceHTML(data,escape);assert.match(html,/110.00/);assert.match(html,/&lt;Player>/);assert.doesNotMatch(html,/<Player>/);assert.match(html,/Source-reported closing reference/);assert.match(html,/Historical injury-report coverage/);
});
