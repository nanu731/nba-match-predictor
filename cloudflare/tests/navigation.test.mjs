import test from 'node:test';
import assert from 'node:assert/strict';
import {readRoute,gameLink,PANELS} from '../public/navigation.mjs';
test('every section and safe game filter round trips, invalid route values are discarded',()=>{
 for(const panel of PANELS) assert.equal(readRoute('#'+panel).panel,panel);
 assert.deepEqual(readRoute(gameLink({date:'2026-11-16',game_id:'401'})),{panel:'archive',game:'401',date:'2026-11-16'});
 assert.deepEqual(readRoute('#archive?date=2026-02-30&game=%3Cscript%3E&team=2'),{panel:'archive',team:'2'});
 assert.deepEqual(readRoute('#unknown'),{panel:'today'});
});
