import test from 'node:test';
import assert from 'node:assert/strict';
import {moneylineValue,moneylineComparisons} from '../src/moneyline.mjs';
import {moneylineView} from '../public/moneyline.mjs';
const date='2026-11-13',now=Date.parse(date+'T18:00:00Z'),stamp=new Date(now).toISOString();
const game={game_id:'123',home_id:'1',away_id:'2',home_team:'Home team',away_team:'Away team',game_date:date,
  status:'STATUS_SCHEDULED',neutral_site:false,completed:false,season_type:2,cup_final:false,tipoff_utc:date+'T23:00:00Z',
  market:{bookmaker:'DraftKings',home_moneyline:-150,away_moneyline:130},
  darko_prediction:{available:true,probability:.6,valid_until:now+3600000}};
const fd={game_id:'123',home_id:'1',away_id:'2',tipoff:game.tipoff_utc,kind:'pregame',updated_at:stamp,
  source_retrieved_at:stamp,source_url:'https://www.fanduel.com/research/nba-predictions-odds-11-13-2026',home_moneyline:-120,away_moneyline:110};
const options={date,now,schedule:{data:[game],retrieved_at:stamp},fanduel:{data:{games:[fd]},retrieved_at:stamp}};

test('moneyline EV uses actual payout with vig, both odds signs, and exact break-even',()=>{
  assert.equal(moneylineValue(.6,-150).verdict,'break_even');
  assert.ok(Math.abs(moneylineValue(.6,100).expected_return-.2)<1e-12);
  assert.ok(Math.abs(moneylineValue(.4,130).expected_return-(-.08))<1e-12);
  assert.equal(moneylineValue(.5,-110).verdict,'negative','beating a de-vigged 50% is insufficient to pay -110');
  assert.equal(moneylineValue(0,200).expected_return,-1);
  assert.equal(moneylineValue(1,-200).expected_return,.5);
  for(const p of [null,NaN,-.1,1.1]) assert.throws(()=>moneylineValue(p,100));
  for(const price of [null,'150',0,99,-99,Infinity,150.5,100001]) assert.throws(()=>moneylineValue(.5,price));
});

test('both sides of each book compare independently; missing books stay missing',()=>{
  const [row]=moneylineComparisons([game],options);
  assert.equal(row.quotes.FanDuel.home.verdict,'positive');
  assert.equal(row.quotes.DraftKings.home.verdict,'break_even');
  assert.equal(row.quotes.DraftKings.away.verdict,'negative');
  assert.equal(row.quotes.Caesars,null);
  const view=moneylineView({games:[row]},now);
  assert.equal(view.count,4);assert.equal(view.best.quote.bookmaker,'FanDuel');assert.equal(view.best.side,'home');
  assert.equal(moneylineView({games:[row]},row.valid_until).count,0);
  const bad={...game,market:{...game.market,away_moneyline:NaN}};
  assert.equal(moneylineComparisons([bad],options)[0].quotes.DraftKings,null);
});

test('stale, future, mismatched and after-tipoff inputs cannot advertise current value',()=>{
  for(const change of [{status:'STATUS_IN_PROGRESS'},{status:'STATUS_POSTPONED'},{completed:true},
    {tipoff_utc:stamp},{game_date:'2026-11-12'},{season_type:3},{cup_final:true}])
    assert.equal(moneylineComparisons([{...game,...change}],options).length,0);
  for(const retrieved_at of [new Date(now-600001).toISOString(),new Date(now+1).toISOString(),'invalid'])
    assert.equal(moneylineComparisons([game],{...options,schedule:{...options.schedule,retrieved_at}}).length,0);
  for(const change of [{home_id:'2'},{tipoff:stamp},{kind:'retrospective'},
    {updated_at:new Date(now-4200001).toISOString()},{updated_at:new Date(now+1).toISOString()},
    {source_retrieved_at:new Date(now+1).toISOString()}]) {
    const [row]=moneylineComparisons([game],{...options,fanduel:{data:{games:[{...fd,...change}]},retrieved_at:stamp}});
    assert.equal(row.quotes.FanDuel,null);assert.ok(row.quotes.DraftKings);
  }
  const [unknownVenue]=moneylineComparisons([{...game,neutral_site:null}],options);
  assert.equal(unknownVenue.probability,null);
  const [unavailable]=moneylineComparisons([{...game,darko_prediction:{...game.darko_prediction,valid_until:now}}],options);
  assert.equal(unavailable.probability,null);assert.equal(moneylineView({games:[unavailable]},now).count,0);
  assert.equal(unavailable.quotes.DraftKings.home.odds,-150);
  assert.equal(unavailable.quotes.DraftKings.home.expected_return,undefined,'never substitutes the Team model');
});


test('all three collected books retain separate prices, source times and expiry',()=>{
  const games=['FanDuel','DraftKings','Caesars'].map((bookmaker,i)=>({...fd,bookmaker,home_moneyline:-120-i*10,
    away_moneyline:100+i*10,updated_at:null,source_url:'https://www.scoredy.com/game/nba-home-vs-away-11132026'}));
  const opts={...options,fanduel:null,multiBook:{data:{games},retrieved_at:stamp}};
  const [row]=moneylineComparisons([game],opts);
  assert.equal(row.quotes.Caesars.home.odds,-140);
  assert.equal(row.quotes.FanDuel.home.odds,-120);
  assert.equal(row.quotes.DraftKings.home.odds,-130);
  assert.equal(moneylineView({games:[row]},now).count,6);
  const old={...opts,multiBook:{...opts.multiBook,data:{games:games.map(q=>({...q,source_retrieved_at:new Date(now-600001).toISOString()}))}}};
  const [expired]=moneylineComparisons([game],old);
  assert.equal(expired.quotes.Caesars,null);assert.equal(expired.quotes.FanDuel,null);
  assert.equal(expired.quotes.DraftKings.home.odds,-150,'fresh ESPN fallback remains correctly attributed');
  games[2].home_id='wrong';
  assert.equal(moneylineComparisons([game],opts)[0].quotes.Caesars,null);
});

test('usable-book view highlights best same-side payout and never revives expired quotes',async()=>{
  const {usableBookPreferences}=await import('../public/moneyline.mjs');
  assert.deepEqual(usableBookPreferences(null),['FanDuel','DraftKings','Caesars']);
  assert.deepEqual(usableBookPreferences(['DraftKings','Injected']),['DraftKings']);assert.deepEqual(usableBookPreferences([]),[]);
  const [row]=moneylineComparisons([game],options);
  assert.equal(moneylineView({games:[row]},now).games[0].best_prices.home,'FanDuel');
  assert.equal(moneylineView({games:[row]},now).games[0].best_prices.away,'DraftKings');
  const filtered=moneylineView({games:[row]},now,['DraftKings']);
  assert.equal(filtered.games[0].best_prices.home,'DraftKings');assert.equal(filtered.count,2);
  assert.equal(moneylineView({games:[row]},now,[]).count,0);
  const expired={...row,quotes:{...row.quotes,FanDuel:{...row.quotes.FanDuel,valid_until:now}}};
  assert.equal(moneylineView({games:[expired]},now).games[0].best_prices.home,'DraftKings');
});
