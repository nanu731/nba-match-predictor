import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {DatabaseSync} from 'node:sqlite';

test('spread report grades identical fixtures, preserves handicap sign and separates pushes from no pick',()=>{
  const db=new DatabaseSync(':memory:');
  try {
    const read=path=>readFileSync(new URL(path,import.meta.url),'utf8');
    db.exec(read('../migrations/0001_initial.sql'));
    const date='2026-12-05',tipoff=date+'T23:00:00.000Z',captured=date+'T22:02:00.000Z';
    const add=(id,margin,overrides={})=>{
      const final={tipoff_utc:tipoff,home_id:'1',away_id:'2',season_type:2,cup_final:false,
        completed:true,status:'STATUS_FINAL',home_score:100+margin,away_score:100};
      const snapshot={tipoff,home_id:'1',away_id:'2',captured_at:captured,team_margin:6,darko_margin:0,
        home_spread:-4,...overrides};
      db.prepare('INSERT INTO results VALUES(?,?,?,?)').run(id,date,2026,JSON.stringify(final));
      db.prepare('INSERT INTO cache(key,payload) VALUES(?,?)').run(`spread:v1:${date}:${id}:${tipoff}`,JSON.stringify(snapshot));
    };
    add('1',3);add('2',4);add('3',1,{home_spread:null});add('4',9,{home_id:'3'});
    add('5',2,{captured_at:tipoff});add('6',2,{captured_at:date+'T22:05:00.001Z'});
    const rows=db.prepare(read('../scripts/evaluate-spreads.sql')).all();
    const market=rows.find(row=>row.name==='Sportsbook'),blend=rows.find(row=>row.name==='Market + models');
    assert.deepEqual([market.regular_season_finals,market.captured_finals,market.matched_finals],[6,3,2]);
    assert.deepEqual([market.missing_line,market.missing_team,market.missing_darko],[1,0,0]);
    assert.deepEqual(JSON.parse(market.day_blocks),{[date]:[2,1]});
    assert.deepEqual([market.no_side_on_decisive_lines,market.market_pushes,market.mean_absolute_error_points],[1,1,.5]);
    assert.deepEqual([blend.covers_correct,blend.covers_wrong,blend.market_pushes,blend.home_margin_bias_points],[1,0,1,0]);
    assert.equal(rows.find(row=>row.name==='Team').covers_wrong,1);
    assert.equal(rows.find(row=>row.name==='DARKO').covers_correct,1);
    const priced={bookmaker:'DraftKings',home_spread:-3.5,spread_prices:{home:-116,away:-104}};
    add('7',6,priced);add('8',2,{...priced,bookmaker:'FanDuel'});add('9',3,{...priced,home_spread:-4});
    add('10',1,{...priced,home_spread:2.5,spread_prices:null});add('11',8,{...priced,darko_margin:null});
    const report=db.prepare(read('../scripts/evaluate-spreads.sql')).all().find(row=>row.name==='Sportsbook');
    const pairs=JSON.parse(report.draftkings_half_points).sort((a,b)=>a[0]-b[0]);
    assert.deepEqual(pairs,[[-2.5,1,null,null],[3.5,6,-116,-104]]);
    const quote={home_spread:2.5,home_moneyline:135,away_moneyline:-150,source_retrieved_at:captured,spread_prices:{home:105,away:-130}};
    const shadow={bookmaker:'FanDuel',home_spread:1,schedule_retrieved_at:captured,draftkings_quote:quote};
    add('12',-1,shadow);add('13',-2,{...shadow,draftkings_quote:null});
    add('14',-3,{...shadow,darko_margin:null,home_spread:null,draftkings_quote:{...quote,spread_prices:null}});
    add('15',-4,{...shadow,draftkings_quote:{...quote,source_retrieved_at:tipoff}});
    const after=db.prepare(read('../scripts/evaluate-spreads.sql')).all().find(row=>row.name==='Sportsbook');
    const games=JSON.parse(after.draft_games);
    assert.equal(games.length,after.matched_finals);
    assert.equal(games.filter(row=>row[3]===0).length,report.matched_finals,'old captures lack the new fields');
    assert.deepEqual(games.filter(row=>row[3]===1).sort((a,b)=>b[0]-a[0]),[
      [-1,6,0,1,2.5,135,-150],[-2,6,0,1,null,null,null],[-4,6,0,1,null,135,-150]
    ]);
    const independent=JSON.parse(after.draft_tracking_games);
    assert.deepEqual(independent.map(row=>row[1]),['12','13','14','15']);
    assert.deepEqual(independent[0],[date,'12',tipoff,-1,6,2.5,135,-150,105,-130]);
    assert.deepEqual(independent[2],[date,'14',tipoff,-3,6,2.5,135,-150,null,null]);
    assert.equal(independent[3][5],null);
  } finally {db.close();}
});
