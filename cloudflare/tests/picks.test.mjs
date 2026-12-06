import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import {dailyPicks,recordDailyPicks,recordSpreadSnapshots,readDailyPicks,gradePick,PICKS_START} from '../src/picks.mjs';
import {parseGameLines,nyDate} from '../src/feeds.mjs';
import {pickCondition} from '../public/picks.mjs';
import {writeCache} from '../src/store.mjs';

// Synthetic examples test line orientation and immutable selections, not forecast performance.
const now=Date.now(),date=nyDate(new Date(now).toISOString()),stamp=new Date(now).toISOString();
const game=(id,p,margin,total,homeSpread=-5)=>({game_id:id,game_date:date,tipoff_utc:new Date(now+7200000).toISOString(),
  home_id:'1',away_id:'2',home_team:'Home',away_team:'Away',completed:false,status:'STATUS_SCHEDULED',season_type:2,cup_final:false,
  prediction:{available:true,score:{available:true,total}},darko_prediction:{available:true,probability:p,valid_until:now+600000,score:{available:true,margin}},
  betting_lines:{bookmaker:'DraftKings',home_spread:homeSpread,total:220}});
const options={date,now,schedule:{data:[],retrieved_at:stamp},teamValidUntil:now+600000};
function memory(t) {
  const raw=new DatabaseSync(':memory:');raw.exec(readFileSync(new URL('../migrations/0001_initial.sql',import.meta.url),'utf8'));t.after(()=>raw.close());
  return {raw,prepare(sql){const statement=raw.prepare(sql);const bound=args=>({bind:(...values)=>bound(values),first:async()=>statement.get(...args)??null,
    all:async()=>({results:statement.all(...args)}),run:async()=>({meta:{changes:Number(statement.run(...args).changes)}})});return bound([]);}};
}

test('line parsing uses paired home/away signs, ignores mismatched identities and rejects inconsistent totals',()=>{
  const row={provider:{id:'100',name:'DraftKings'},homeTeamOdds:{team:{id:'1'}},awayTeamOdds:{team:{id:'2'}},
    pointSpread:{home:{close:{line:'-5.5'}},away:{close:{line:'+5.5'}}},total:{over:{close:{line:'o220.5'}},under:{close:{line:'u220.5'}}}};
  assert.deepEqual(parseGameLines([row],'1','2'),{bookmaker:'DraftKings',home_spread:-5.5,total:220.5});
  row.pointSpread.home.close.odds='-116';row.pointSpread.away.close.odds='-104';
  assert.deepEqual(parseGameLines([row],'1','2').spread_prices,{home:-116,away:-104});
  row.pointSpread.away.close.odds='-3.5';
  assert.equal(parseGameLines([row],'1','2').spread_prices,undefined);
  row.moneyline={home:{close:{odds:'-220'}},away:{close:{odds:'+190'}}};
  assert.deepEqual(parseGameLines([row],'1','2').spread_moneylines,{home:-220,away:190});
  const incomplete=structuredClone(row);delete incomplete.moneyline.away.close;
  incomplete.awayTeamOdds.moneyLine=190;
  assert.equal(parseGameLines([incomplete],'1','2').spread_moneylines,undefined);
  assert.equal(parseGameLines([incomplete,{...row,provider:{id:'other',name:'FanDuel'}}],'1','2').spread_moneylines,undefined);
  const mismatched=structuredClone(row);mismatched.pointSpread.away.close.line='+4.5';
  assert.equal(parseGameLines([mismatched],'1','2').spread_moneylines,undefined);
  assert.equal(parseGameLines([row],'2','1'),null);
  const inconsistent=structuredClone(row);inconsistent.pointSpread.away.close.line='-5.5';inconsistent.total.under.close.line='u221.5';
  assert.equal(parseGameLines([inconsistent],'1','2'),null);
  assert.equal(parseGameLines([row,row],'1','2'),null);
  assert.equal(parseGameLines([{...row,pointSpread:undefined,total:undefined,overUnder:0}],'1','2'),null);
});

test('winner, total and spread rank their intended models and preserve spread sign for favorites and underdogs',()=>{
  const rows=[game('a',.8,8,224),game('b',.35,1,208),game('c',.6,3,226)];
  const picks=dailyPicks(rows,options);
  assert.equal(picks.winner[0].game_id,'a');assert.equal(picks.winner[0].side,'home');
  assert.equal(picks.total[0].game_id,'b');assert.equal(picks.total[0].direction,'Under');assert.equal(picks.total[0].gap,12);
  assert.equal(picks.spread[0].game_id,'b');assert.equal(picks.spread[0].side,'away');assert.equal(picks.spread[0].line,5);assert.equal(picks.spread[0].gap,4);
  const same=dailyPicks([rows[0]],options);assert.equal(same.spread[0].gap,3);assert.equal(same.total[0].projection,224);
  assert.equal(rows[0].betting_lines.home_spread,-5,'selection does not mutate feed data');
});

test('only unstarted games and fresh estimates qualify; equal lines produce no lean',()=>{
  const row=game('a',.8,8,224);
  for(const change of [{completed:true},{status:'STATUS_IN_PROGRESS'},{tipoff_utc:stamp},{game_date:'2020-01-01'},{season_type:3},{cup_final:true}])
    assert.equal(dailyPicks([{...row,...change}],options).winner.length,0);
  assert.equal(dailyPicks([row],{...options,schedule:{data:[],retrieved_at:new Date(now-600001).toISOString()}}).winner.length,0);
  const expired={...row,darko_prediction:{...row.darko_prediction,valid_until:now}};
  assert.equal(dailyPicks([expired],options).spread.length,0);
  assert.equal(dailyPicks([row],{...options,teamValidUntil:now}).total.length,0);
  const even=game('even',.5,5,220);assert.equal(dailyPicks([even],options).winner.length,0);assert.equal(dailyPicks([even],options).total.length,0);assert.equal(dailyPicks([even],options).spread.length,0);
});

test('recent matched FanDuel article lines take priority by market; stale or mismatched articles use DraftKings',()=>{
  const row=game('a',.8,8,224),quote={game_id:'a',home_id:'1',away_id:'2',tipoff:row.tipoff_utc,kind:'pregame',
    source_retrieved_at:stamp,updated_at:stamp,total:230,home_spread:-7,source_url:'https://www.fanduel.com/research/example'};
  const fd=q=>({...options,fanduel:{data:{games:[q]},retrieved_at:stamp}});
  const preferred=dailyPicks([row],fd(quote));assert.equal(preferred.total[0].quote.bookmaker,'FanDuel');assert.equal(preferred.total[0].direction,'Under');assert.equal(preferred.spread[0].gap,1);
  for(const changed of [{...quote,home_id:'2'},{...quote,tipoff:stamp},{...quote,updated_at:new Date(now-4200001).toISOString()},{...quote,updated_at:new Date(now+1).toISOString()}])
    assert.equal(dailyPicks([row],fd(changed)).total[0].quote.bookmaker,'DraftKings');
  assert.equal(dailyPicks([row],fd({...quote,total:undefined})).total[0].quote.bookmaker,'DraftKings');
});

test('spread observations freeze synchronized pregame margins and lines, including passes and missing inputs',async t=>{
  const db=memory(t);
  const row={...game('tracked',.6,5.5,220,-5.5),tipoff_utc:new Date(now+57*60000).toISOString()};
  row.prediction.score.margin=4.123456;
  row.betting_lines.spread_prices={home:-116,away:-104};
  row.betting_lines.spread_moneylines={home:-220,away:190};
  const unavailable={...row,game_id:'missing',darko_prediction:null,betting_lines:null};
  const rows=dailyPicks([row,unavailable],options).spreadSnapshots;
  assert.equal(rows.length,2);
  assert.equal(rows[0].home_spread,-5.5);
  assert.deepEqual(rows[0].spread_prices,{home:-116,away:-104});
  assert.deepEqual(rows[0].draftkings_quote,{home_spread:-5.5,home_moneyline:-220,away_moneyline:190,
    spread_prices:{home:-116,away:-104},source_retrieved_at:stamp});
  assert.equal(rows[0].source_retrieved_at,stamp);
  assert.equal(rows[0].source_updated_at,null);
  assert.equal(rows[0].bookmaker,'DraftKings');
  assert.equal(rows[0].team_margin,4.123456);
  assert.equal(rows[0].darko_margin,5.5);
  assert.equal(rows[1].darko_margin,null);
  assert.equal(rows[1].bookmaker,null);
  assert.equal(rows[1].home_spread,null);
  assert.equal(rows[1].draftkings_quote,null);
  assert.equal(dailyPicks([row],{...options,teamValidUntil:now}).spreadSnapshots[0].team_margin,null);
  for(const minutes of [54,61]) {
    const other={...row,tipoff_utc:new Date(now+minutes*60000).toISOString()};
    assert.equal(dailyPicks([other],options).spreadSnapshots.length,0);
  }
  const fd={data:{games:[{game_id:row.game_id,home_id:'1',away_id:'2',tipoff:row.tipoff_utc,
    kind:'pregame',source_retrieved_at:stamp,updated_at:stamp,home_spread:0,source_url:'https://www.fanduel.com/research/example'}]},retrieved_at:stamp};
  const alternate=dailyPicks([row],{...options,fanduel:fd}).spreadSnapshots[0];
  assert.equal(alternate.home_spread,0);
  assert.equal(alternate.bookmaker,'FanDuel');
  assert.equal(alternate.spread_prices,null);
  assert.deepEqual(alternate.draftkings_quote,rows[0].draftkings_quote);
  assert.equal(alternate.source_updated_at,stamp);
  await recordSpreadSnapshots(db,rows);
  await recordSpreadSnapshots(db,[alternate,{...rows[0],game_id:'late-write',tipoff:new Date(now+54*60000).toISOString()}]);
  assert.equal(db.raw.prepare('SELECT COUNT(*) AS n FROM cache').get().n,2);
  const key=`spread:v1:${date}:${row.game_id}:${row.tipoff_utc}`;
  assert.deepEqual(JSON.parse(db.raw.prepare('SELECT payload FROM cache WHERE key=?').get(key).payload),rows[0]);
});

test('winner refreshes before slate lock while other categories wait then remain permanent',async t=>{
  const db=memory(t),first=dailyPicks([game('first',.8,8,224)],options);
  const captureDate=PICKS_START;
  await recordDailyPicks(db,{...first,winner:first.winner,total:[],spread:[]},captureDate,now);
  const later=dailyPicks([game('later',.9,10,230)],options);
  await recordDailyPicks(db,later,captureDate,now);
  const saved=await readDailyPicks(db,captureDate,date,now);
  assert.equal(saved.entries.winner.game_id,'later');assert.equal(saved.entries.total.game_id,'later');assert.equal(saved.entries.spread.game_id,'later');
  const after=await readDailyPicks(db,captureDate,date,now+86400000);
  assert.equal(after.entries.winner.game_id,'later','saved picks remain visible after their source expires');
  const race=memory(t);
  await recordDailyPicks(race,{...first,total:[],spread:[],winner:[{...first.winner[0],tipoff:new Date(now-60000).toISOString(),valid_until:now+600000}]},PICKS_START,now-120000);
  assert.equal(race.raw.prepare('SELECT count(*) AS n FROM cache').get().n,0,'database clock blocks a stale inference from saving after tipoff');
  const beforeNoon=Date.parse('2026-11-09T16:59:00Z');
  const future={...first.winner[0],valid_until:beforeNoon+3600000,tipoff:new Date(beforeNoon+3600000).toISOString()};
  await recordDailyPicks(db,{winner:[future]},'2026-11-09',beforeNoon);
  assert.equal(db.raw.prepare("SELECT count(*) AS n FROM cache WHERE key LIKE 'daily-pick:v1:2026-11-09%'").get().n,0);
});

test('settlement grades winner, totals and spreads including pushes; schedule changes are not graded',()=>{
  const final={...game('a',.8,8,224),status:'STATUS_FINAL',completed:true,home_score:112,away_score:108};
  const base={game_id:'a',home_id:'1',away_id:'2',tipoff:final.tipoff_utc};
  assert.equal(gradePick({...base,category:'winner',side:'home'},final).state,'correct');
  assert.equal(gradePick({...base,category:'winner',side:'away'},final).state,'incorrect');
  assert.equal(gradePick({...base,category:'total',direction:'Over',quote:{value:220}},final).state,'push');
  assert.equal(gradePick({...base,category:'total',direction:'Under',quote:{value:221}},final).state,'correct');
  assert.equal(gradePick({...base,category:'spread',side:'home',line:-5},final).state,'incorrect');
  assert.equal(gradePick({...base,category:'spread',side:'away',line:4},final).state,'push');
  assert.equal(gradePick({...base,category:'winner',side:'home'},{...final,tipoff_utc:stamp}).state,'ungraded');
  assert.equal(gradePick({...base,category:'winner',side:'home'},{...final,home_score:108}).state,'pending');
});

test('ESPN finals update the displayed result without altering the saved pick or price',async t=>{
  const db=memory(t),picks=dailyPicks([game('first',.8,8,224)],options);
  await recordDailyPicks(db,picks,PICKS_START,now);
  const original=db.raw.prepare("SELECT payload FROM cache WHERE key=?").get(`daily-pick:v1:${PICKS_START}:total`).payload;
  const final={...game('first',.8,8,224),status:'STATUS_FINAL',completed:true,home_score:112,away_score:108};
  db.raw.prepare('INSERT INTO results(game_id,game_date,season,payload) VALUES(?,?,?,?)').run('first',date,2026,JSON.stringify(final));
  const displayed=await readDailyPicks(db,PICKS_START,date,now+86400000);
  assert.equal(displayed.entries.winner.result.state,'correct');
  assert.equal(displayed.entries.total.result.state,'push');assert.equal(displayed.entries.spread.result.state,'incorrect');
  assert.equal(db.raw.prepare('SELECT payload FROM cache WHERE key=?').get(`daily-pick:v1:${PICKS_START}:total`).payload,original);
});

test('calendar endpoint rejects dates before launch, invalid dates and future dates before reading the database',async()=>{
  const {default:worker}=await import('../src/worker.mjs');
  for(const date of ['2026-11-07','2026-02-30','2099-01-01','nonsense']) {
    const response=await worker.fetch(new Request(`https://example.test/api/picks?date=${date}`),{});
    assert.equal(response.status,400);
  }
});


test('pick explanations match spread and total boundaries without implying a cover probability',()=>{
  const team={category:'spread',side:'home',home:'Home team'};
  assert.match(pickCondition({...team,line:5}),/loses by 4 points or fewer.*5-point loss is a push/);
  assert.match(pickCondition({...team,line:5.5}),/loses by 5 points or fewer/);
  assert.match(pickCondition({...team,line:-5}),/wins by more than 5 points.*5-point win is a push/);
  assert.match(pickCondition({...team,line:.5}),/^Correct if this team wins\.$/);
  assert.match(pickCondition({category:'total',direction:'Over',quote:{value:220}}),/more than 220 points combined.*Exactly 220 is a push/);
  assert.match(pickCondition({category:'total',direction:'Under',quote:{value:220.5}}),/^Correct if the teams score fewer than 220.5 points combined\.$/);
});


test('a better current winner replaces the prior choice before first tipoff and preserves revisions',async t=>{
  const db=memory(t),first=dailyPicks([game('a',.9,8,224)],options);
  await recordDailyPicks(db,first,PICKS_START,now);
  const next=dailyPicks([game('a',.78,8,224),game('b',.82,8,224)],options);
  await recordDailyPicks(db,next,PICKS_START,now+1000);
  const saved=await readDailyPicks(db,PICKS_START,date,now+1000);
  assert.equal(saved.entries.winner.game_id,'b');assert.equal(saved.entries.winner.probability,.82);
  assert.equal(saved.entries.total.game_id,'a');assert.equal(saved.entries.spread.game_id,'a');
  const old=db.raw.prepare("SELECT payload FROM cache WHERE key LIKE 'daily-pick-revision:v1:%'").all().map(row=>JSON.parse(row.payload));
  assert.equal(old.length,1);assert.equal(old[0].game_id,'a');assert.equal(old[0].probability,.9);
  await recordDailyPicks(db,next,PICKS_START,now+2000);
  assert.equal(db.raw.prepare("SELECT count(*) AS n FROM cache WHERE key LIKE 'daily-pick-revision:v1:%'").get().n,1,'unchanged selections do not duplicate history');
});

test('the first slate tipoff freezes the winner even if its own game starts much later',async t=>{
  const db=memory(t),early={...game('early',.6,3,222),tipoff_utc:new Date(now+60000).toISOString()},late=game('late',.8,8,224);
  const first=dailyPicks([early,late],options);await recordDailyPicks(db,first,PICKS_START,now);
  const laterNow=now+60001,better={...game('better',.99,12,230),darko_prediction:{available:true,probability:.99,valid_until:laterNow+600000,score:{available:true,margin:12}}};
  const refreshed=dailyPicks([{...early,status:'STATUS_IN_PROGRESS'},better],{...options,now:laterNow,schedule:{data:[],retrieved_at:new Date(laterNow).toISOString()},teamValidUntil:laterNow+600000});
  await recordDailyPicks(db,refreshed,PICKS_START,laterNow);
  assert.equal((await readDailyPicks(db,PICKS_START,date,laterNow)).entries.winner.game_id,'late');
  const stale={...first,lock_at:new Date(now-1000).toISOString(),winner:[{...better.darko_prediction,...first.winner[0],game_id:'stale',valid_until:now+600000}]};
  await recordDailyPicks(db,stale,PICKS_START,now-2000);
  assert.equal((await readDailyPicks(db,PICKS_START,date,now)).entries.winner.game_id,'late','database clock blocks stale inference crossing the cutoff');
  assert.equal(db.raw.prepare("SELECT count(*) AS n FROM cache WHERE key LIKE 'daily-pick-revision:v1:%'").get().n,0);
});
