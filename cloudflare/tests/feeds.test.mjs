import test from 'node:test';
import assert from 'node:assert/strict';
import {parseSchedule, parseTeams, parseNews, parseStandings, parseAvailability, fetchSchedule, fetchResults, fetchTeams, fetchNews, fetchStandings, fetchAvailability, safeEspnLink, safeTeamLogo, timestamp, validDate} from '../src/feeds.mjs';

// Synthetic parser fixtures never enter model history or saved predictions.
const game = (id = 'fixture-1') => ({id, date:'2024-01-16T00:00Z', season:{year:2024, type:2}, status:{type:{name:'STATUS_FINAL', completed:true}}, competitions:[{neutralSite:false, notes:[], competitors:[{homeAway:'away', team:{id:'2', displayName:'Away fixture'}, score:'105'}, {homeAway:'home', team:{id:'1', displayName:'Home fixture'}, score:'110'}]}]});
const payload = (...events) => ({events});
const player = (id, status = null, team = 'BOS') => ({player_id:id, sport:'nba', full_name:`Fixture ${id}`, team, injury_status:status, injury_body_part:'Ankle', news_updated:1793822400000});
const standings = () => ({season:{year:2027}, children:[{standings:{entries:Array.from({length:30}, (_, i) => ({team:{id:String(i+1),displayName:`Fixture team ${i+1}`},stats:[{name:'wins',value:3},{name:'losses',value:2}]}))}}]});
const response = body => ({ok:true, status:200, json:async () => body});

test('schedule preserves home/away, Eastern date, season, neutral unknown and Cup scope', () => {
  const row = parseSchedule(payload(game()))[0];
  assert.equal(row.game_date, '2024-01-15'); assert.equal(row.tipoff_utc,'2024-01-16T00:00:00Z');
  assert.equal(row.season,2023); assert.equal(row.home_id,'1'); assert.equal(row.away_id,'2'); assert.equal(row.home_score,110);
  assert.equal(row.neutral_site,false); assert.equal(row.cup_final,false);
  const other = game(); delete other.competitions[0].neutralSite; other.competitions[0].notes=[{headline:'NBA Cup Championship'}];
  assert.equal(parseSchedule(payload(other))[0].neutral_site,null); assert.equal(parseSchedule(payload(other))[0].cup_final,true);
  assert.deepEqual(parseSchedule(payload()),[]);
  for (const bad of [{}, {events:null}, {events:{}}, payload(game(),game())]) assert.throws(() => parseSchedule(bad));
  for (const mutate of [g=>{g.date='2024-02-30T00:00Z';},g=>{g.season.year=2023;},g=>{g.status.type.completed='true';},g=>{g.competitions[0].competitors[0].homeAway='home';},g=>{g.competitions[0].competitors[0].team.id='1';},g=>{g.competitions[0].competitors[0].score='110';},g=>{g.competitions[0].competitors[0].score='-1';},g=>{g.competitions[0].competitors[0].score='abc';}]) {
    const bad=game(); mutate(bad); assert.throws(() => parseSchedule(payload(bad)));
  }
});

test('unsafe logos/colors are omitted without losing the game or source orientation', () => {
  const decorated=game(); const home=decorated.competitions[0].competitors[1].team;
  home.abbreviation='HME'; home.color='123ABC'; home.logo='https://a.espncdn.com/i/teamlogos/nba/500/atl.png';
  assert.equal(parseSchedule(payload(decorated))[0].home_logo,home.logo);
  for (const bad of ['http://a.espncdn.com/i/teamlogos/nba/atl.png','https://a.espncdn.com.evil.example/i/teamlogos/nba/atl.png','https://a.espncdn.com/i/teamlogos/nba/atl.svg','https://a.espncdn.com/i/teamlogos/nba/atl.png?x=1','https://a.espncdn.com/i/teamlogos/nba/atl.png\n']) assert.equal(safeTeamLogo(bad),null);
  home.logo='javascript:alert(1)'; home.color='123456; color:red';
  const row=parseSchedule(payload(decorated))[0]; assert.equal(row.home_logo,null); assert.equal(row.home_color,null); assert.equal(row.home_abbreviation,'HME');
});

test('finals preserve verified overtime and never treat an absent or invalid period as regulation',()=>{
  const event=game();event.status.period=5;
  assert.equal(parseSchedule(payload(event))[0].overtime,true);
  event.status.period=4;
  assert.equal(parseSchedule(payload(event))[0].overtime,false);
  for(const period of [undefined,null,0,-1,4.5,'4']) {
    event.status.period=period;
    assert.equal(parseSchedule(payload(event))[0].overtime,null);
  }
  delete event.status.period;event.competitions[0].status={period:6};
  assert.equal(parseSchedule(payload(event))[0].overtime,true);
});

test('team catalogue preserves IDs/names and allows only default ESPN logo', () => {
  const teams={sports:[{leagues:[{teams:[{team:{id:'1',displayName:'Team fixture',abbreviation:'TST',logos:[{href:'https://a.espncdn.com/i/teamlogos/nba/500/atl.png',rel:['default']}]}},{team:{id:'2',displayName:'Second team',logos:[{href:'https://evil.example/logo.png',rel:['default']}]}}]}]}]};
  const rows=parseTeams(teams); assert.equal(rows[0].team,'Team fixture'); assert.equal(rows[1].logo,null);
  teams.sports[0].leagues[0].teams[1].team.id='1'; assert.throws(() => parseTeams(teams));
});

test('news retains safe original links, accepts numeric source IDs, and omits unsafe entries', () => {
  const article={id:123,headline:'Fixture headline',published:'2026-11-05T12:06:19Z',links:{web:{href:'https://www.espn.com/nba/story/_/id/123/fixture'}}};
  const rows=parseNews({articles:[article,article,{...article,links:{web:{href:'https://espn.com.evil.example/story'}}}]});
  assert.equal(rows.length,1); assert.equal(rows[0].id,'123'); assert.equal(rows[0].published,'2026-11-05T12:06:19Z');
  for (const value of ['javascript:alert(1)','http://www.espn.com/story','https://www.espn.com.evil.example/story','https://user:secret@espn.com/story','https://espn.com/story\n','https://espn.com\\evil']) assert.equal(safeEspnLink(value),null);
  assert.deepEqual(parseNews({articles:[]}),[]); assert.throws(() => parseNews({}));
  assert.equal(timestamp('2026-02-30T00:00Z'),null); assert.equal(validDate('2026-02-30'),false);
});

test('standings require all 30 exact identities, requested season, and integer win/loss counts', () => {
  const valid=standings(); const rows=parseStandings(valid,2026); assert.equal(rows.length,30); assert.equal(rows[0].team_id,'1'); assert.equal(rows[0].games_played,5);
  assert.throws(() => parseStandings(valid,2025));
  for (const year of [null,2026.5,'2026',Infinity]) assert.throws(() => parseStandings(valid,year));
  for (const value of [null,-1,1.5,'3',true,Infinity]) {const bad=standings(); bad.children[0].standings.entries[0].stats[0].value=value; assert.throws(() => parseStandings(bad,2026));}
  const missing=standings(); missing.children[0].standings.entries.pop(); assert.throws(() => parseStandings(missing,2026));
  const duplicate=standings(); duplicate.children[0].standings.entries[1].team.id='1'; assert.throws(() => parseStandings(duplicate,2026));
});

test('Sleeper keeps supplied injury facts separate from unknown publication time and fantasy teams', () => {
  const source={'1':player('1','Out'),'2':player('2','DTD'),'3':player('3'),'4':player('4','Future unknown label','OTHER'),BOS:{player_id:'BOS',sport:'nba',position:'DEF'}};
  const rows=parseAvailability(source); assert.equal(rows.length,3); assert.equal(rows[0].team_id,'2'); assert.equal(rows[0].reported_status,'Out');
  assert.equal(rows[1].normalized_status,'uncertain'); assert.equal(rows[2].normalized_status,'unknown'); assert.equal(rows[2].team_id,null);
  assert.ok(rows.every(row=>row.reported_at===null && row.news_updated_at));
  source['1'].injury_notes='Available tonight'; const conflict=parseAvailability(source)[0];
  assert.equal(conflict.reported_status,'Out'); assert.equal(conflict.normalized_status,'unknown'); assert.equal(conflict.comment_conflict,true);
  source['1'].injury_notes='Not available tonight'; assert.equal(parseAvailability(source)[0].conflict,false);
  source['1'].injury_status='__proto__'; assert.equal(parseAvailability(source)[0].normalized_status,'unknown');
  const malformed={...source,'1':{...source['1'],player_id:'2'}}; assert.throws(() => parseAvailability(malformed));
  assert.throws(() => parseAvailability({})); assert.throws(() => parseAvailability({BOS:{sport:'nba',position:'DEF'}}));
  assert.deepEqual(parseAvailability({'3':player('3')}),[]);
});

test('fetch adapters enforce date, HTTP errors, timeout signal, and monthly history scope', async () => {
  const urls=[]; const fetcher=async(url,options)=>{urls.push(url); assert.ok(options.signal instanceof AbortSignal); return response(payload(game()));};
  assert.equal((await fetchSchedule('2024-01-15',{fetcher})).length,1); assert.equal((await fetchSchedule('2024-01-16',{fetcher})).length,0);
  assert.match(urls[0],/dates=20240115&limit=1000$/u);
  await assert.rejects(fetchSchedule('2024-02-30',{fetcher}));
  await assert.rejects(fetchSchedule('2024-01-15',{fetcher:async()=>({ok:false,status:503})}),/503/u);
  const cup=game('cup'); cup.competitions[0].notes=[{headline:'In-Season Tournament Championship'}];
  const playoffs=game('playoffs'); playoffs.season.type=3;
  const scheduled=game('scheduled'); scheduled.status.type={name:'STATUS_SCHEDULED',completed:false};
  const rows=await fetchResults('202401',{fetcher:async()=>response(payload(game(),cup,playoffs,scheduled))}); assert.equal(rows.length,1);
  await assert.rejects(fetchResults('202413',{fetcher}));
  await assert.rejects(fetchResults('202401',{fetcher:async()=>response({events:Array(1000).fill(game())})}),/truncated/u);
  await assert.rejects(fetchResults('202401',{fetcher:async()=>{const zero=game(); zero.competitions[0].competitors[0].score='0'; return response(payload(zero));}}),/invalid scores/u);
  await assert.rejects(fetchTeams({fetcher:async()=>response({})}));
  assert.deepEqual(await fetchNews({fetcher:async()=>response({articles:[]})}),[]);
  assert.equal((await fetchStandings(2026,{fetcher:async()=>response(standings())})).length,30);
  assert.equal((await fetchAvailability({fetcher:async()=>response({'1':player('1','Out')})})).length,1);
});
