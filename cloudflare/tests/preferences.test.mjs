import test from 'node:test';
import assert from 'node:assert/strict';
import {readPreferences,savePreferences} from '../public/preferences.mjs';
import {readRoute} from '../public/navigation.mjs';
test('browser preferences validate model and team values and tolerate blocked storage',()=>{
 const store={value:null,getItem(){return this.value;},setItem(key,value){this.value=value;}};
 assert.equal(readPreferences(store).model,'darko');
 assert.equal(savePreferences({model:'team',team:'favorites',favorites:['2','2','x',3]},store),true);
 assert.deepEqual(readPreferences(store),{model:'team',team:'favorites',favorites:['2']});
 const blocked={getItem(){throw Error();},setItem(){throw Error();}};
 assert.deepEqual(readPreferences(blocked),{model:'darko',team:'all',favorites:[]});assert.equal(savePreferences({},blocked),false);
 assert.equal(readRoute('#archive?month=season&team=2&q=Miami').q,'Miami');
 assert.equal(readRoute('#today?model=team&date=2026-11-17').model,'team');
 assert.equal(readRoute('#archive?month=2026-99').month,undefined);
});
