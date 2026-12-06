import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import {fanduelArticle,impliedProbability,fairProbability,parseFanduel,refreshVegas,readVegas,captureMarket,parseClosingMarket} from '../src/vegas.mjs';
import {comparisonStats} from '../public/vegas.mjs';
import {writeCache} from '../src/store.mjs';
import {nyDate,parseMarketOdds} from '../src/feeds.mjs';

function memory(t) {
  const raw=new DatabaseSync(':memory:');
  raw.exec(readFileSync(new URL('../migrations/0001_initial.sql',import.meta.url),'utf8'));
  t.after(()=>raw.close());
  return {raw,prepare(sql) {
    const stmt=raw.prepare(sql);
    const bound=args=>({bind:(...values)=>bound(values),first:async()=>stmt.get(...args)??null,
      all:async()=>({results:stmt.all(...args)}),run:async()=>({meta:{changes:Number(stmt.run(...args).changes)}})});
    return bound([]);
  }};
}
const block=(text,style='normal')=>({style,children:[{text}]});
const matchup=(date,now)=>({game_id:'123',game_date:date,tipoff_utc:new Date(now+7200000).toISOString(),
  home_id:'1',away_id:'27',home_team:'Atlanta Hawks',away_team:'Washington Wizards',status:'STATUS_SCHEDULED',
  completed:false,season_type:2,cup_final:false,neutral_site:false});
function html(date,now,{blocks,updated,published,slug}={}) {
  const article={slug:slug??fanduelArticle(date).split('/').at(-1),firstPublishedAt:published??new Date(now-7200000).toISOString(),
    publishedDate:updated??new Date(now-3600000).toISOString(),body:JSON.stringify(blocks??[
      block('Washington Wizards vs. Atlanta Hawks','h3'),block('Projected Favorite: Wizards (99%)'),block('Moneyline: Hawks -150, Wizards +130')])};
  return `<script type="application/json" id="__NEXT_DATA__">${JSON.stringify({props:{pageProps:{article}}})}</script>`;
}
const bundle={score:{margin_coefficients:[3],difference_scale:[1]}};
async function prepare(db,date,now,game=matchup(date,now)) {
  const stamp=new Date(now).toISOString();
  await writeCache(db,`schedule:${date}`,[game],stamp);
  await writeCache(db,`darko:${date}`,{source:'DARKO',date,model_id:'darko_rotation_preview_v1',ratings_as_of:stamp,rotation_as_of:stamp,
    games:[{game_id:game.game_id,home_id:game.home_id,away_id:game.away_id,possessions:100,
      ratings:{home:{offense:2,defense:1},away:{offense:0,defense:0}}}]},stamp);
  return game;
}

test('American prices normalize both sides and invalid or missing prices cannot imply a probability',()=>{
  assert.equal(impliedProbability(-150),.6);assert.equal(impliedProbability(100),.5);
  assert.ok(Math.abs(fairProbability(-150,130)-69/119)<1e-12);
  assert.ok(Math.abs(fairProbability(-150,130)+fairProbability(130,-150)-1)<1e-12);
  for(const bad of [0,99,-99,NaN,Infinity,'-150',null,100001]) assert.throws(()=>impliedProbability(bad));
  assert.throws(()=>fanduelArticle('2026-02-30'));
});

test('FanDuel article prices match team identities regardless of heading or moneyline order and ignore outside projections',()=>{
  const now=Date.now(),date=nyDate(new Date(now).toISOString()),game=matchup(date,now);
  const parsed=parseFanduel(html(date,now),date,[game],now);
  assert.equal(parsed.source,'FanDuel Research');assert.equal(parsed.quotes.length,1);
  assert.equal(parsed.quotes[0].home_id,'1');assert.equal(parsed.quotes[0].home_moneyline,-150);
  assert.equal(parsed.quotes[0].away_moneyline,130);
  assert.ok(Math.abs(parsed.quotes[0].home_probability-69/119)<1e-12);
  assert.throws(()=>parseFanduel(html(date,now),date,[{...game,away_team:'Boston Celtics'}],now));
  for(const change of [{slug:'other-date'},{updated:new Date(now+1000).toISOString()},
    {blocks:[block('Washington Wizards vs. Atlanta Hawks','h3'),block('Moneyline: Hawks -150, Hawks +130')]},
    {blocks:[block('Washington Wizards vs. Atlanta Hawks','h3'),block('Moneyline: Hawks -150')]},
    {blocks:[block('Washington Wizards vs. Atlanta Hawks','h3'),block('Moneyline: Hawks -150, Wizards +130'),block('Moneyline: Hawks -160, Wizards +140')]}])
    assert.throws(()=>parseFanduel(html(date,now,change),date,[game],now));
});

test('pregame comparisons keep the same-time DARKO estimate and freeze once the game starts',async t=>{
  const db=memory(t),now=Date.now(),date=nyDate(new Date(now).toISOString());
  const game=await prepare(db,date,now);
  let requests=0;
  const fetcher=async()=>{requests++;return new Response(html(date,now));};
  const first=await refreshVegas(db,bundle,date,{fetcher,now});
  const saved=first.data.games[0];
  assert.equal(saved.kind,'pregame');assert.ok(saved.darko_probability>.5);
  assert.ok(Date.parse(saved.captured_at)<Date.parse(game.tipoff_utc));
  await writeCache(db,`darko:${date}`,{unusable:true},new Date(now+900000).toISOString());
  await writeCache(db,`schedule:${date}`,[game],new Date(now+900000).toISOString());
  const missing=await refreshVegas(db,bundle,date,{fetcher,now:now+900000});
  assert.deepEqual(missing.data.games[0],saved);
  const after=Date.parse(game.tipoff_utc)+1;
  await writeCache(db,`darko:${date}`,{unusable:true},new Date(after).toISOString());
  const frozen=await refreshVegas(db,bundle,date,{fetcher:()=>assert.fail('A finished slate must not refetch prices'),now:after});
  assert.deepEqual(frozen.data.games[0],saved);assert.equal(requests,2);
  const output=await readVegas(db,date.slice(0,7),date,bundle,after);
  assert.equal(output.games[0].comparable,true);
  assert.equal(output.games[0].comparison_probability,saved.darko_probability);
});

test('an unconfirmed venue cannot create a paired DARKO comparison',async t=>{
  const db=memory(t),now=Date.now(),date=nyDate(new Date(now).toISOString());
  await prepare(db,date,now,{...matchup(date,now),neutral_site:null});
  const result=await refreshVegas(db,bundle,date,{fetcher:async()=>new Response(html(date,now)),now});
  assert.equal(result.data.games[0].darko_probability,null);
  assert.equal((await readVegas(db,date.slice(0,7),date,bundle,now)).games[0].comparable,false);
});

test('a changed tipoff needs a fresh paired capture rather than reusing the old game time',async t=>{
  const db=memory(t),now=Date.now(),date=nyDate(new Date(now).toISOString());
  const game=await prepare(db,date,now);
  const first=await refreshVegas(db,bundle,date,{fetcher:async()=>new Response(html(date,now)),now});
  const later=now+7200001,revised={...game,tipoff_utc:new Date(now+10800000).toISOString()};
  await prepare(db,date,later,revised);
  const next=await refreshVegas(db,bundle,date,{fetcher:async()=>new Response(html(date,later)),now:later});
  assert.notEqual(next.data.games[0].tipoff,first.data.games[0].tipoff);
  assert.equal(next.data.games[0].tipoff,revised.tipoff_utc);
  assert.ok(Date.parse(next.data.games[0].captured_at)>Date.parse(first.data.games[0].captured_at));
  assert.equal((await readVegas(db,date.slice(0,7),date,bundle,later)).games[0].comparable,true);
});

test('retrospective article backfills never count as a paired pregame test',async t=>{
  const db=memory(t),now=Date.now(),date=nyDate(new Date(now).toISOString());
  const game={...matchup(date,now),tipoff_utc:new Date(now-60000).toISOString(),status:'STATUS_FINAL',completed:true,home_score:110,away_score:100};
  await prepare(db,date,now,game);
  const cached=await refreshVegas(db,bundle,date,{fetcher:async()=>new Response(html(date,now)),now});
  assert.equal(cached.data.games[0].kind,'retrospective');assert.equal(cached.data.games[0].darko_probability,null);
  const output=await readVegas(db,date.slice(0,7),date,bundle,now);
  assert.equal(output.games[0].comparable,false);
});

test('a download that crosses tipoff cannot acquire a pregame label and failed refreshes preserve earlier comparisons',async t=>{
  const db=memory(t),now=Date.now(),date=nyDate(new Date(now).toISOString());
  const game={...matchup(date,now),tipoff_utc:new Date(now+20).toISOString()};
  await prepare(db,date,now,game);
  const result=await refreshVegas(db,bundle,date,{now,fetcher:async()=>{
    await new Promise(resolve=>setTimeout(resolve,35));return new Response(html(date,now));
  }});
  assert.equal(result.data.games[0].kind,'retrospective');
  const nextDate=nyDate(new Date(now+86400000).toISOString());
  // Separate records keep the failed-download check independent of the tipoff-crossing case.
  await prepare(db,nextDate,now+86400000);
  const good=await refreshVegas(db,bundle,nextDate,{now:now+86400000,fetcher:async()=>new Response(html(nextDate,now+86400000))});
  const failed=await refreshVegas(db,bundle,nextDate,{now:now+86400000+900000,fetcher:async()=>new Response('Unavailable',{status:503})});
  assert.deepEqual(failed.data,good.data);assert.ok(failed.error);
});

test('comparison summaries use matched completed games, keep even picks separate and score probability error',()=>{
  const row=(p,q,won=true)=>({comparison_probability:p,market:{home_probability:q},final:won?{home:110,away:100}:{home:100,away:110}});
  const stats=comparisonStats([row(.6,.4),row(.4,.6,false),row(.5,.5),row(null,.6),{...row(.7,.6),final:null}]);
  assert.equal(stats.games,3);assert.equal(stats.darko.correct,2);assert.equal(stats.darko.picks,2);
  assert.equal(stats.market.correct,0);assert.equal(stats.market.picks,2);
  assert.ok(Math.abs(stats.darko.brier-.19)<1e-12);
  assert.equal(stats.disagreements,2);assert.equal(stats.darko_disagreements_correct,2);
  assert.equal(comparisonStats([]).darko.brier,null);
});

test('workflow article uploads require a recent acquisition and preserve the last valid pair on rejection',async t=>{
  const db=memory(t),now=Date.now(),date=nyDate(new Date(now).toISOString());
  await prepare(db,date,now);
  const document=html(date,now).match(/>([\s\S]*?)<\/script>/)[1];
  const article=JSON.parse(document).props.pageProps.article;
  const good=await refreshVegas(db,bundle,date,{now,article,retrievedAt:new Date(now-1000).toISOString(),
    fetcher:()=>assert.fail('Uploaded articles must not download again from Cloudflare')});
  assert.equal(good.error,null);assert.ok(good.data.games[0].darko_probability>.5);
  for(const bad of [{retrievedAt:new Date(now-301000).toISOString()},
    {retrievedAt:new Date(now+1000).toISOString()},
    {article:{...article,slug:'other'}},
    {article:{...article,body:'x'.repeat(150001)}}]) {
    const failed=await refreshVegas(db,bundle,date,{now,article,retrievedAt:new Date(now-1000).toISOString(),...bad});
    assert.ok(failed.error);assert.deepEqual(failed.data,good.data);
  }
});

const bookRow=(home='-150',away='+130')=>({provider:{id:'100',name:'DraftKings'},homeTeamOdds:{teamId:'1'},awayTeamOdds:{teamId:'27'},
  moneyline:{home:{close:{odds:home},live:{odds:'-9000'}},away:{close:{odds:away},live:{odds:'+4000'}}}});

test('sportsbook parser requires the named provider and correct sides and never substitutes live prices',()=>{
  assert.deepEqual(parseMarketOdds([bookRow()],'1','27'),{bookmaker:'DraftKings',home_moneyline:-150,away_moneyline:130});
  assert.equal(parseMarketOdds([{...bookRow(),provider:{id:'100',name:'Other'}}],'1','27'),null);
  assert.equal(parseMarketOdds([bookRow(),bookRow()],'1','27'),null);
  assert.equal(parseMarketOdds([bookRow()],'27','1'),null);
  const liveOnly=bookRow();delete liveOnly.moneyline.home.close;delete liveOnly.moneyline.away.close;
  assert.equal(parseMarketOdds([liveOnly],'1','27'),null);
  assert.equal(parseMarketOdds([bookRow('0','+130')],'1','27'),null);
});

test('market captures update before tipoff, keep the latest pair after tipoff, and prefer the primary book',async t=>{
  const db=memory(t),now=Date.now(),date=nyDate(new Date(now).toISOString());
  const game=await prepare(db,date,now);
  await refreshVegas(db,bundle,date,{fetcher:async()=>new Response(html(date,now)),now});
  game.market=parseMarketOdds([bookRow()],'1','27');
  await writeCache(db,`schedule:${date}`,[game],new Date(now).toISOString());
  await captureMarket(db,bundle,date,now);
  let data=await readVegas(db,date.slice(0,7),date,bundle,now);
  assert.equal(data.games[0].market.bookmaker,'DraftKings');assert.equal(data.games[0].comparable,true);
  const later=now+300000;game.market=parseMarketOdds([bookRow('-200','+170')],'1','27');
  await writeCache(db,`schedule:${date}`,[game],new Date(later).toISOString());
  await captureMarket(db,bundle,date,later);
  data=await readVegas(db,date.slice(0,7),date,bundle,later);
  const frozen=data.games[0].market;
  assert.equal(frozen.home_moneyline,-200);
  const after=Date.parse(game.tipoff_utc)+1;game.market=parseMarketOdds([bookRow('-9000','+4000')],'1','27');
  await writeCache(db,`schedule:${date}`,[game],new Date(after).toISOString());
  await captureMarket(db,bundle,date,after);
  assert.equal((await readVegas(db,date.slice(0,7),date,bundle,after)).games[0].market.home_moneyline,-200);
});

test('reported closing lines require a matching completed game and do not replace the saved DARKO probability',async t=>{
  const db=memory(t),now=Date.now(),date=nyDate(new Date(now).toISOString());
  const game=await prepare(db,date,now);
  game.market=parseMarketOdds([bookRow()],'1','27');
  await writeCache(db,`schedule:${date}`,[game],new Date(now).toISOString());
  await captureMarket(db,bundle,date,now);
  const before=(await readVegas(db,date.slice(0,7),date,bundle,now)).games[0];
  const summary={header:{id:'123',competitions:[{date:game.tipoff_utc,status:{type:{name:'STATUS_FINAL',completed:true}},
    competitors:[{homeAway:'home',team:{id:'1'}},{homeAway:'away',team:{id:'27'}}]}]},pickcenter:[bookRow('-250','+210')]};
  assert.equal(parseClosingMarket(summary,{...game,tipoff:game.tipoff_utc},now).closing_home_handicap,null);
  summary.pickcenter[0].pointSpread={home:{close:{line:'-5.5'}},away:{close:{line:'+5.5'}}};
  const closing=parseClosingMarket(summary,{...game,tipoff:game.tipoff_utc},now);
  assert.equal(closing.closing_home_handicap,-5.5);
  const after=Date.parse(game.tipoff_utc)+1000;
  await writeCache(db,`schedule:${date}`,[{...game,status:'STATUS_FINAL',completed:true,home_score:110,away_score:100}],new Date(after).toISOString());
  await writeCache(db,`market-close:${date}:123`,closing,new Date(after).toISOString());
  const result=(await readVegas(db,date.slice(0,7),date,bundle,after)).games[0];
  assert.equal(result.comparison_probability,before.comparison_probability);
  assert.equal(result.market.home_moneyline,-250);assert.equal(result.market.closing,true);assert.equal(result.comparable,true);
  assert.throws(()=>parseClosingMarket({...summary,header:{...summary.header,id:'other'}},{...game,tipoff:game.tipoff_utc}));
  const live=structuredClone(summary);live.header.competitions[0].status.type={name:'STATUS_IN_PROGRESS',completed:false};
  assert.throws(()=>parseClosingMarket(live,{...game,tipoff:game.tipoff_utc}));
});

test('closing collection is bounded and skips already accepted closing lines',async t=>{
  const {refreshClosingMarkets}=await import('../src/vegas.mjs');
  const db=memory(t),now=Date.now(),date=nyDate(new Date(now).toISOString());
  const games=Array.from({length:4},(_,i)=>({...matchup(date,now),game_id:String(123+i),tipoff_utc:new Date(now-60000).toISOString(),
    status:'STATUS_FINAL',completed:true,home_score:110,away_score:100}));
  await writeCache(db,`schedule:${date}`,games,new Date(now).toISOString());
  const calls=[];
  const fetcher=async url=>{
    const id=new URL(url).searchParams.get('event');calls.push(id);
    return Response.json({header:{id,competitions:[{date:games[0].tipoff_utc,status:{type:{name:'STATUS_FINAL',completed:true}},
      competitors:[{homeAway:'home',team:{id:'1'}},{homeAway:'away',team:{id:'27'}}]}]},pickcenter:[bookRow()]});
  };
  await refreshClosingMarkets(db,bundle,date,{now,fetcher});
  assert.equal(calls.length,3);
  await refreshClosingMarkets(db,bundle,date,{now,fetcher});
  assert.equal(calls.length,4);assert.equal(new Set(calls).size,4);
});

test('invalid primary captures cannot hide a valid fallback or inherit its old identities through closing data',async t=>{
  const db=memory(t),now=Date.now(),date=nyDate(new Date(now).toISOString());
  const game=await prepare(db,date,now);
  await refreshVegas(db,bundle,date,{now,fetcher:async()=>new Response(html(date,now))});
  const base=(await readVegas(db,date.slice(0,7),date,bundle,now)).games[0].market;
  await writeCache(db,`vegas-market:${date}`,{date,games:[{...base,bookmaker:'DraftKings',home_id:'99',darko_probability:.99}]});
  const valid=(await readVegas(db,date.slice(0,7),date,bundle,now)).games[0];
  assert.equal(valid.market.bookmaker,'FanDuel');assert.notEqual(valid.comparison_probability,.99);
  const after=Date.parse(game.tipoff_utc)+1;
  await writeCache(db,`schedule:${date}`,[{...game,status:'STATUS_FINAL',completed:true,home_score:110,away_score:100}]);
  await writeCache(db,`vegas:${date}`,{date,games:[{...base,tipoff:new Date(after+60000).toISOString(),darko_probability:.98}]});
  await writeCache(db,`market-close:${date}:123`,{game_id:'123',home_id:'1',away_id:'27',tipoff:game.tipoff_utc,
    bookmaker:'DraftKings',home_moneyline:-150,away_moneyline:130,home_probability:69/119,closing:true,source_retrieved_at:new Date(after).toISOString()});
  const result=(await readVegas(db,date.slice(0,7),date,bundle,after)).games[0];
  assert.equal(result.comparable,false);assert.equal(result.market.kind,'retrospective');
  assert.notEqual(result.comparison_probability,.99);assert.notEqual(result.comparison_probability,.98);
});

test('closing recovery includes games finalized across a month boundary',async t=>{
  const {refreshClosingMarkets}=await import('../src/vegas.mjs');
  const db=memory(t),date='2026-11-30',today='2026-12-01',tipoff='2026-12-01T03:00:00Z',now=Date.parse('2026-12-01T06:00:00Z');
  await writeCache(db,`schedule:${date}`,[{...matchup(date,now),tipoff_utc:tipoff,status:'STATUS_FINAL',completed:true,home_score:110,away_score:100}]);
  let calls=0;
  await refreshClosingMarkets(db,bundle,today,{now,fetcher:async()=>{
    calls++;return Response.json({header:{id:'123',competitions:[{date:tipoff,status:{type:{name:'STATUS_FINAL',completed:true}},
      competitors:[{homeAway:'home',team:{id:'1'}},{homeAway:'away',team:{id:'27'}}]}]},pickcenter:[bookRow()]});
  }});
  assert.equal(calls,1);
  assert.ok(db.raw.prepare('SELECT payload FROM cache WHERE key=?').get(`market-close:${date}:123`).payload);
});

test('FanDuel spread and total lines follow the named team, not the article projection',()=>{
  const now=Date.now(),date=nyDate(new Date(now).toISOString()),game=matchup(date,now);
  const parsed=parseFanduel(html(date,now,{blocks:[block('Washington Wizards vs. Atlanta Hawks','h3'),
    block('Projected Favorite: Wizards (99%)'),block('Spread: Hawks (-6.5)'),block('Total: 224.5'),block('Moneyline: Hawks -150, Wizards +130')]}),date,[game],now);
  assert.equal(parsed.quotes[0].home_spread,-6.5);assert.equal(parsed.quotes[0].total,224.5);
  const away=parseFanduel(html(date,now,{blocks:[block('Washington Wizards vs. Atlanta Hawks','h3'),
    block('Spread: Wizards (-4.5)'),block('Total: 0'),block('Moneyline: Hawks -150, Wizards +130')]}),date,[game],now);
  assert.equal(away.quotes[0].home_spread,4.5);assert.equal(away.quotes[0].total,undefined);
});
