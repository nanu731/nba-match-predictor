import test from 'node:test';
import assert from 'node:assert/strict';
import {coverSpread} from '../src/spread-cover.mjs';

const line=(home,away)=>({bookmaker:'DraftKings',home_spread:-6.5,spread_moneylines:{home,away},spread_prices:{home:-105,away:-115}});

test('published handicaps and cover probabilities match the frozen Python model',()=>{
  for(const [home,away,margin,chance] of [[-270,220,7.890573453149932,.5396849782459646],
    [250,-285,-2.168048233748373,.7293999892964883],[-100000,100000,31.0936038545836,.9433947381324278]]) {
    const spread=coverSpread(9,line(home,away),123);
    assert.ok(Math.abs(spread.model_home_handicap+margin)<1e-10);
    assert.ok(Math.abs(spread.probability-chance)<1e-10);
    assert.equal(spread.side,margin>6.5?'home':'away');
    assert.equal(spread.price,margin>6.5?-105:-115);
    assert.equal(spread.book_home_handicap,-6.5);
  }
});

test('pick’em, missing comparisons and missing payouts stay distinct',()=>{
  const even=coverSpread(0,{...line(100,100),home_spread:0},123);
  assert.equal(even.side,null); assert.equal(even.probability,.5);
  assert.equal(coverSpread(9,{...line(-270,220),spread_moneylines:null},123),null);
  assert.equal(coverSpread(9,{...line(-270,220),bookmaker:'FanDuel'},123),null);
  assert.equal(coverSpread(null,line(-270,220),123),null);
  const unpriced=coverSpread(9,{...line(-270,220),spread_prices:{}},123);
  assert.equal(unpriced.side,'home'); assert.equal(unpriced.break_even,null);
});
