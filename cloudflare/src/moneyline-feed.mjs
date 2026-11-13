import {nyDate,timestamp,validDate} from './feeds.mjs';
import {readCache,refreshCache,isFresh} from './store.mjs';
import {impliedProbability} from './vegas.mjs';

export const MONEYLINE_SOURCE='https://www.scoredy.com/basketball';
const BOOKS=['FanDuel','DraftKings','Caesars'];
export const safeMoneylineSource=value=>typeof value==='string'&&/^https:\/\/(www\.)?scoredy\.com\/game\/nba-[a-z0-9-]+$/.test(value);
const normalize=value=>typeof value==='string'?value.toLowerCase().replace(/^la clippers$/,'los angeles clippers').replace(/[^a-z0-9]/g,''):'';
const text=value=>value.replace(/<[^>]*>/g,'').trim();
const eligible=(game,date,now)=>game.game_date===date&&game.status==='STATUS_SCHEDULED'&&game.completed===false&&
  game.season_type===2&&game.cup_final===false&&Date.parse(game.tipoff_utc)>now;
const matching=(home,away,start,game)=>normalize(game.home_team)===normalize(home)&&normalize(game.away_team)===normalize(away)&&
  Date.parse(start)>=Date.parse(game.tipoff_utc)&&Date.parse(start)-Date.parse(game.tipoff_utc)<=15*60000;

export function parseMoneylinePage(html,url,date,games,now=Date.now()) {
  if(!safeMoneylineSource(url)||!validDate(date)||typeof html!=='string'||html.length>1000000) throw new Error('Invalid moneyline source page.');
  const events=[...html.matchAll(/<script\b[^>]*type=["']application\/ld\+json["'][^>]*>([\s\S]*?)<\/script>/gi)]
    .map(match=>JSON.parse(match[1])).filter(row=>row['@type']==='SportsEvent');
  if(events.length!==1) throw new Error('Ambiguous moneyline event identity.');
  const event=events[0],start=timestamp(event.startDate);
  if(event.organizer?.name!=='NBA'||!start||nyDate(start)!==date||Date.parse(start)<=now) return [];
  const candidates=games.filter(game=>eligible(game,date,now)&&matching(event.homeTeam?.name,event.awayTeam?.name,start,game));
  if(candidates.length!==1) throw new Error('Moneyline event does not match a unique scheduled game.');
  const game=candidates[0];
  const tables=[...html.matchAll(/<h3\b[^>]*>\s*Moneyline\s*<\/h3>\s*<table\b[^>]*>([\s\S]*?)<\/table>/gi)];
  if(tables.length!==1) throw new Error('Full-game moneyline comparison is unavailable.');
  const table=tables[0][1],heads=[...table.matchAll(/<th\b[^>]*>([\s\S]*?)<\/th>/gi)].map(match=>text(match[1]));
  if(heads.length!==3||heads[0]!=='Sportsbook'||new Set(heads.map(normalize)).size!==3) throw new Error('Moneyline table sides are ambiguous.');
  const home=heads.findIndex(name=>normalize(name)===normalize(game.home_team));
  const away=heads.findIndex(name=>normalize(name)===normalize(game.away_team));
  if(home<1||away<1||home===away) throw new Error('Moneyline table team identity does not match.');
  const seen=new Set(),quotes=[];
  for(const row of table.matchAll(/<tr\b[^>]*>([\s\S]*?)<\/tr>/gi)) {
    const cells=[...row[1].matchAll(/<td\b[^>]*>([\s\S]*?)<\/td>/gi)].map(match=>text(match[1]));
    if(!BOOKS.includes(cells[0])) continue;
    if(cells.length!==3||seen.has(cells[0])) throw new Error('Duplicate or malformed sportsbook moneyline.');
    seen.add(cells[0]);
    if([cells[home],cells[away]].some(value=>/^[-—–]$/.test(value)||value==='')) continue;
    const money=value=>{
      if(!/^[-+]?\d+(?:\.0+)?$/.test(value)) throw new Error('Invalid American moneyline.');
      const price=Number(value);impliedProbability(price);return price;
    };
    quotes.push({game_id:game.game_id,home_id:game.home_id,away_id:game.away_id,tipoff:game.tipoff_utc,
      bookmaker:cells[0],home_moneyline:money(cells[home]),away_moneyline:money(cells[away]),
      source_retrieved_at:new Date(now).toISOString(),updated_at:null,source_url:url});
  }
  return quotes;
}

export function moneylineLinks(html,date,games,now=Date.now()) {
  if(typeof html!=='string'||html.length>2000000) throw new Error('Invalid moneyline listing.');
  const links=new Map();
  for(const row of html.matchAll(/<a\b([^>]*)>([\s\S]*?)<\/a>/gi)) {
    if(!/class=["'][^"']*\bgame-row\b[^"']*["']/.test(row[1])) continue;
    const path=row[1].match(/href=["'](\/game\/nba-[a-z0-9-]+)["']/)?.[1];
    if(!path) continue;
    const names=[...row[2].matchAll(/<span\b[^>]*class=["']team-name\b[^"']*["'][^>]*>([\s\S]*?)<\/span>/gi)].map(match=>text(match[1]));
    const time=row[2].match(/data-time=["'](\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})["']/)?.[1];
    const start=time?timestamp(time.replace(' ','T')+'Z'):null;
    if(names.length!==2||!start||nyDate(start)!==date) continue;
    const matches=games.filter(game=>eligible(game,date,now)&&matching(names[1],names[0],start,game));
    if(matches.length>1) throw new Error('Ambiguous listed moneyline game.');
    if(!matches.length) continue;
    if(links.has(matches[0].game_id)&&links.get(matches[0].game_id)!==path) throw new Error('Duplicate listed moneyline game.');
    links.set(matches[0].game_id,path);
  }
  if(links.size>15) throw new Error('Too many NBA games for a daily moneyline refresh.');
  return [...links.values()].map(path=>'https://www.scoredy.com'+path);
}

export async function refreshMoneylineFeed(db,date,{fetcher=fetch,now=Date.now()}={}) {
  if(!validDate(date)||date!==nyDate(new Date(now).toISOString())) throw new Error('Invalid moneyline date.');
  const started=Date.now(),observed=()=>now+Math.max(0,Date.now()-started);
  return refreshCache(db,`moneyline-feed:${date}`,240,async previous=>{
    const schedule=await readCache(db,`schedule:${date}`);
    if(!isFresh(schedule,600,observed())||!Array.isArray(schedule.data)) throw new Error('A fresh schedule is required for moneylines.');
    const current=schedule.data.filter(game=>eligible(game,date,observed()));
    if(!current.length) return {date,games:[],failed_games:[]};
    const get=async url=>{
      const response=await fetcher(url,{signal:AbortSignal.timeout(8000)});
      if(!response.ok) throw new Error('Moneyline source is unavailable.');
      return response.text();
    };
    const links=moneylineLinks(await get(MONEYLINE_SOURCE),date,current,observed());
    if(!links.length) throw new Error('No scheduled games were found in the moneyline source.');
    const games=[],failures=[];
    for(let i=0;i<links.length;i+=3) {
      const results=await Promise.allSettled(links.slice(i,i+3).map(async url=>parseMoneylinePage(await get(url),url,date,current,observed())));
      results.forEach((result,index)=>{
        const url=links[i+index];
        if(result.status==='fulfilled') games.push(...result.value);
        else {failures.push(url);games.push(...(previous?.games??[]).filter(game=>game.source_url===url));}
      });
    }
    if(failures.length===links.length) throw new Error('All moneyline game pages failed; saved prices retained.');
    return {date,games,failed_games:failures};
  },{now});
}
