import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import {parseMoneylinePage,moneylineLinks,refreshMoneylineFeed,MONEYLINE_SOURCE,safeMoneylineSource} from '../src/moneyline-feed.mjs';
import {writeCache} from '../src/store.mjs';

const date='2026-11-13',now=Date.parse('2026-11-13T17:00:00Z');
const game={game_id:'fixture',game_date:date,home_id:'11',away_id:'18',home_team:'Home Fixture',away_team:'Away Fixture',
  tipoff_utc:'2026-11-14T00:00:00Z',status:'STATUS_SCHEDULED',completed:false,season_type:2,cup_final:false};
const path='/game/nba-away-fixture-vs-home-fixture-11142026',url='https://www.scoredy.com'+path;
const listing=(g=game,p=path)=>`<a href="${p}" class="game-row"><span class="countdown" data-time="2026-11-14 00:10:00"></span><span class="team-name ">${g.away_team}</span><span class="team-name ">${g.home_team}</span></a>`;
const page=({g=game,rows,heads,start='2026-11-14T00:10:00Z'}={})=>`<script type="application/ld+json">${JSON.stringify({'@type':'SportsEvent',startDate:start,homeTeam:{name:g.home_team},awayTeam:{name:g.away_team},organizer:{name:'NBA'}})}</script>
<h3>Moneyline</h3><table class="comparison-table"><thead><tr>${(heads??['Sportsbook',g.away_team,g.home_team]).map(s=>`<th>${s}</th>`).join('')}</tr></thead><tbody>${(rows??[['DraftKings','-150.00','+130.00'],['FanDuel','-155.00','+135.00'],['Caesars','-145.00','+125.00']]).map(r=>'<tr>'+r.map(s=>`<td><span class="odds-val">${s}</span></td>`).join('')+'</tr>').join('')}</tbody></table>`;
function memory(t) {
  const raw=new DatabaseSync(':memory:');
  raw.exec(readFileSync(new URL('../migrations/0001_initial.sql',import.meta.url),'utf8'));
  t.after(()=>raw.close());
  return {prepare(sql) {
    const statement=raw.prepare(sql),bound=args=>({bind:(...values)=>bound(values),first:async()=>statement.get(...args)??null,
      run:async()=>({meta:{changes:Number(statement.run(...args).changes)}})});
    return bound([]);
  }};
}

test('moneyline page maps three named books by explicit team headers and preserves unknown quote time',()=>{
  const quotes=parseMoneylinePage(page(),url,date,[game],now);
  assert.equal(quotes.length,3);assert.deepEqual(quotes.map(q=>[q.bookmaker,q.away_moneyline,q.home_moneyline]),[
    ['DraftKings',-150,130],['FanDuel',-155,135],['Caesars',-145,125]]);
  assert.ok(quotes.every(q=>q.tipoff===game.tipoff_utc&&q.updated_at===null&&q.source_url===url));
  const swapped=parseMoneylinePage(page({heads:['Sportsbook',game.home_team,game.away_team]}),url,date,[game],now);
  assert.equal(swapped[0].home_moneyline,-150);assert.equal(swapped[0].away_moneyline,130);
  assert.equal(safeMoneylineSource('https://scoredy.com.evil/game/nba-fixture'),false);
  assert.equal(safeMoneylineSource(url+'?token=private'),false);
});

test('moneyline identity, full-game market and earlier ESPN tipoff are required',()=>{
  for(const html of [page({heads:['Sportsbook',game.away_team,'Wrong Team']}),page({rows:[['Caesars','0','100']]}),
    page({rows:[['Caesars','-150','130'],['Caesars','-155','135']]}),page({heads:['Sportsbook',game.home_team,game.home_team]}),
    page().replace('<h3>Moneyline</h3>','<h3>First Half Moneyline</h3>'),page({start:'2026-11-13T23:55:00Z'}),
    page({start:'2026-11-14T00:30:00Z'})]) assert.throws(()=>parseMoneylinePage(html,url,date,[game],now));
  assert.throws(()=>parseMoneylinePage(page(),url,date,[{...game,status:'STATUS_IN_PROGRESS'}],now));
  assert.throws(()=>parseMoneylinePage(page(),url,date,[game],Date.parse(game.tipoff_utc)));
  assert.deepEqual(parseMoneylinePage(page({start:'2026-11-15T00:10:00Z'}),url,date,[game],now),[]);
  assert.deepEqual(parseMoneylinePage(page({rows:[['Caesars','—','+130']]}),url,date,[game],now),[]);
});

test('listing follows only unique matching upcoming NBA game links with bounded scheduled-start tolerance',()=>{
  assert.deepEqual(moneylineLinks(listing(),date,[game],now),[url]);
  assert.deepEqual(moneylineLinks(listing().replace(path,'/game/nfl-fixture'),date,[game],now),[]);
  assert.deepEqual(moneylineLinks(listing(),date,[{...game,tipoff_utc:'2026-11-14T00:15:00Z'}],now),[]);
  assert.deepEqual(moneylineLinks(listing(),date,[game],Date.parse(game.tipoff_utc)),[]);
  assert.throws(()=>moneylineLinks(listing()+listing(game,'/game/nba-another'),date,[game],now));
});

test('scheduled collector rate-limits downloads and keeps old acquisition times on partial failures',async t=>{
  const db=memory(t),stamp=new Date(now).toISOString(),other={...game,game_id:'other',home_team:'Second Home',away_team:'Second Away'};
  const otherPath='/game/nba-second-away-vs-second-home-11142026',otherUrl='https://www.scoredy.com'+otherPath;
  await writeCache(db,`schedule:${date}`,[game,other],stamp);
  let fail='',calls=0;
  const fetcher=async u=>{calls++;if(fail==='all'||u===fail) return new Response('',{status:503});
    return new Response(u===MONEYLINE_SOURCE?listing()+listing(other,otherPath):page({g:u===otherUrl?other:game}));};
  const first=await refreshMoneylineFeed(db,date,{fetcher,now});
  assert.equal(first.error,null);assert.equal(first.data.games.length,6);assert.equal(calls,3);
  await refreshMoneylineFeed(db,date,{fetcher,now:now+1000});assert.equal(calls,3);
  fail=otherUrl;
  const partial=await refreshMoneylineFeed(db,date,{fetcher,now:now+241000});
  assert.equal(partial.error,null);assert.deepEqual(partial.data.failed_games,[otherUrl]);
  assert.equal(partial.data.games.find(q=>q.game_id==='other').source_retrieved_at,first.data.games.find(q=>q.game_id==='other').source_retrieved_at);
  fail='all';
  const failed=await refreshMoneylineFeed(db,date,{fetcher,now:now+482000});
  assert.ok(failed.error);assert.equal(failed.payload,partial.payload);assert.equal(failed.retrieved_at,partial.retrieved_at);
});

test('collector rejects stale schedules without downloading prices',async t=>{
  const db=memory(t);await writeCache(db,`schedule:${date}`,[game],new Date(now-601000).toISOString());
  const result=await refreshMoneylineFeed(db,date,{fetcher:()=>assert.fail('must not fetch'),now});
  assert.ok(result.error);assert.equal(result.data,null);
});
