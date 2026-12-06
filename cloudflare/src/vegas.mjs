import {nyDate,timestamp,validDate,parseMarketOdds,parseGameLines} from './feeds.mjs';
import {readCache,writeCache,refreshCache,isFresh} from './store.mjs';
import {SAVED_FORECAST_START as ARCHIVE_START,readArchive} from './archive.mjs';
import {darkoPrediction} from './lineup.mjs';

export function fanduelArticle(date) {
  if(!validDate(date)) throw new Error('Invalid odds date.');
  const [year,month,day]=date.split('-');
  return `https://www.fanduel.com/research/nba-predictions-odds-${Number(month)}-${Number(day)}-${year}`;
}
export function impliedProbability(odds) {
  if(!Number.isInteger(odds)||Math.abs(odds)<100||Math.abs(odds)>100000) throw new Error('Invalid American moneyline.');
  return odds<0?-odds/(-odds+100):100/(odds+100);
}
export function fairProbability(home,away) {
  const h=impliedProbability(home),a=impliedProbability(away);
  return h/(h+a);
}
const normalize=value=>value.toLowerCase().replace(/^la clippers$/,'los angeles clippers').replace(/[^a-z0-9]/g,'');

export function parseFanduel(html,date,games,now=Date.now()) {
  if(typeof html!=='string'||html.length>1500000) throw new Error('Invalid FanDuel article size.');
  const embedded=html.match(/<script\b(?=[^>]*\bid=["']__NEXT_DATA__["'])[^>]*>([\s\S]*?)<\/script>/i)?.[1];
  const article=embedded&&JSON.parse(embedded)?.props?.pageProps?.article;
  return parseFanduelArticle(article,date,games,now);
}

export function parseFanduelArticle(article,date,games,now=Date.now()) {
  const published=timestamp(article?.firstPublishedAt),updated=timestamp(article?.publishedDate);
  if(article?.slug!==fanduelArticle(date).split('/').at(-1)||!published||!updated||
     Date.parse(updated)<Date.parse(published)||Date.parse(updated)>now||Date.parse(published)>now||
     typeof article.body!=='string'||article.body.length>150000)
    throw new Error('FanDuel article identity or dates are unavailable.');
  const blocks=JSON.parse(article.body);
  if(!Array.isArray(blocks)||blocks.length>1000) throw new Error('Invalid FanDuel article body.');
  const quotes=new Map();let matchup=null,lines={};
  for(const block of blocks) {
    const text=Array.isArray(block.children)?block.children.map(child=>typeof child.text==='string'?child.text:'').join(''):'';
    if(block.style==='h3') {
      lines={};
      const names=text.split(/\s+vs\.?\s+/i).map(normalize);
      const matches=games.filter(game=>game.game_date===date&&names.length===2&&new Set(names).size===2&&
        names.includes(normalize(game.home_team))&&names.includes(normalize(game.away_team)));
      matchup=matches.length===1?matches[0]:null;
    }
    if(!matchup) continue;
    const spread=text.match(/^Spread:\s*(.+?)\s*\(([+−-]?\d+(?:\.\d+)?)\)\s*$/);
    if(spread) {
      const matching=['home','away'].filter(side=>normalize(matchup[side+'_team']).endsWith(normalize(spread[1])));
      const value=Number(spread[2].replace('−','-'));
      if(matching.length===1&&Math.abs(value)<=60&&Number.isInteger(value*2)) lines.home_spread=matching[0]==='home'?value:-value;
    }
    const total=text.match(/^Total:\s*(\d+(?:\.\d+)?)\s*$/);
    if(total&&Number(total[1])>=100&&Number(total[1])<=400&&Number.isInteger(Number(total[1])*2)) lines.total=Number(total[1]);
    if(!text.startsWith('Moneyline:')) continue;
    const match=text.match(/^Moneyline:\s*(.+?)\s+([+−-]\d+),\s*(.+?)\s+([+−-]\d+)\s*$/);
    if(!match) throw new Error('Unrecognized FanDuel moneyline format.');
    const sides=[[match[1],match[2]],[match[3],match[4]]];
    const price=team=>{
      const matches=sides.filter(([name])=>normalize(team).endsWith(normalize(name)));
      if(matches.length!==1) throw new Error('Ambiguous FanDuel team identity.');
      return Number(matches[0][1].replace('−','-'));
    };
    const home=price(matchup.home_team),away=price(matchup.away_team);
    if(normalize(sides[0][0])===normalize(sides[1][0])||quotes.has(matchup.game_id)) throw new Error('Duplicate FanDuel matchup.');
    quotes.set(matchup.game_id,{game_id:matchup.game_id,home_id:matchup.home_id,away_id:matchup.away_id,tipoff:matchup.tipoff_utc,
      home_moneyline:home,away_moneyline:away,home_probability:fairProbability(home,away),...lines});
  }
  if(!quotes.size) throw new Error('No matched FanDuel moneylines are published.');
  return {source:'FanDuel Research',source_url:fanduelArticle(date),published_at:published,updated_at:updated,quotes:[...quotes.values()]};
}

export async function refreshVegas(db,bundle,date,{fetcher=fetch,now=Date.now(),article,retrievedAt}={}) {
  const started=Date.now();
  if(!validDate(date)||date<ARCHIVE_START||date>nyDate(new Date(now).toISOString())) throw new Error('Invalid comparison date.');
  return refreshCache(db,`vegas:${date}`,article?0:840,async previous=>{
    const schedule=await readCache(db,`schedule:${date}`);
    if(!schedule?.data?.length) throw new Error('Schedule is unavailable for odds matching.');
    // Completed comparisons never need another article download.
    if(previous?.games?.length&&previous.games.every(row=>Date.parse(row.tipoff)<=now)&&
       schedule.data.every(game=>previous.games.some(row=>row.game_id===game.game_id&&row.tipoff===game.tipoff_utc&&
         row.home_id===game.home_id&&row.away_id===game.away_id))) return previous;
    let source;
    if(article) {
      const retrieved=Date.parse(timestamp(retrievedAt));
      if(!Number.isFinite(retrieved)||retrieved>now||now-retrieved>300000) throw new Error('FanDuel article acquisition is stale.');
      source=parseFanduelArticle(article,date,schedule.data,now);
    } else {
      const response=await fetcher(fanduelArticle(date),{signal:AbortSignal.timeout(15000)});
      if(!response.ok) throw new Error(`FanDuel article returned ${response.status}.`);
      source=parseFanduel(await response.text(),date,schedule.data,now);
    }
    const feed=await readCache(db,`darko:${date}`);
    const observed=now+Math.max(0,Date.now()-started);
    const old=new Map((previous?.games??[]).map(row=>[row.game_id,row]));
    for(const quote of source.quotes) {
      const prior=old.get(quote.game_id),game=schedule.data.find(row=>row.game_id===quote.game_id);
      if(prior&&(prior.home_id!==quote.home_id||prior.away_id!==quote.away_id)) continue;
      const sameTip=!prior||prior.tipoff===quote.tipoff;
      if(prior&&sameTip&&Date.parse(prior.tipoff)<=observed) continue;
      const pregame=isFresh(schedule,1200,observed)&&game.status==='STATUS_SCHEDULED'&&game.completed===false&&
        Date.parse(quote.tipoff)>observed&&Date.parse(source.updated_at)<Date.parse(quote.tipoff);
      const eligible=pregame&&game.season_type===2&&game.cup_final===false&&typeof game.neutral_site==='boolean';
      const prediction=eligible?darkoPrediction(bundle,game,feed,observed):null;
      if((Number.isFinite(prior?.darko_probability)||!sameTip)&&!prediction?.available) continue;
      const captured=new Date(observed).toISOString();
      old.set(quote.game_id,{...quote,source_url:source.source_url,published_at:source.published_at,updated_at:source.updated_at,
        captured_at:captured,source_retrieved_at:retrievedAt??captured,kind:pregame?'pregame':'retrospective',darko_probability:prediction?.available?prediction.probability:null,
        darko_inputs:prediction?.available?prediction.input_source:null});
    }
    return {date,games:[...old.values()]};
  },{now});
}

export async function readVegas(db,month,today,bundle,now=Date.now()) {
  const archive=await readArchive(db,month,today,bundle,ARCHIVE_START);
  const {results}=await db.prepare('SELECT payload,retrieved_at,error FROM cache WHERE key BETWEEN ? AND ? AND payload IS NOT NULL')
    .bind(`vegas:${month}-01`,`vegas:${month}-31`).all();
  const quotes=new Map(results.flatMap(row=>JSON.parse(row.payload).games.map(quote=>[quote.game_id,{...quote,
    stale:!isFresh({data:quote,retrieved_at:quote.captured_at,error:row.error},4200,now)}])));
  const [current,closed]=await Promise.all([
    db.prepare('SELECT payload FROM cache WHERE key BETWEEN ? AND ? AND payload IS NOT NULL').bind(`vegas-market:${month}-01`,`vegas-market:${month}-31`).all(),
    db.prepare('SELECT payload FROM cache WHERE key BETWEEN ? AND ? AND payload IS NOT NULL').bind(`market-close:${month}-01:`,`market-close:${month}-31:~`).all()
  ]);
  const captures=new Map(current.results.flatMap(row=>JSON.parse(row.payload).games.map(quote=>[quote.game_id,quote])));
  const closings=new Map(closed.results.map(row=>JSON.parse(row.payload)).map(quote=>[quote.game_id,quote]));
  archive.games=archive.games.map(game=>{
    let quote=[captures.get(game.game_id),quotes.get(game.game_id)].find(row=>row&&
      row.home_id===game.home_id&&row.away_id===game.away_id&&row.tipoff===game.tipoff);
    const close=game.final?closings.get(game.game_id):null;
    if(close&&close.home_id===game.home_id&&close.away_id===game.away_id&&close.tipoff===game.tipoff) {
      const paired=quote?.kind==='pregame'&&Number.isFinite(quote.darko_probability)&&Date.parse(quote.captured_at)<Date.parse(game.tipoff);
      quote={...quote,...close,kind:paired?'pregame':'retrospective',captured_at:paired?quote.captured_at:close.source_retrieved_at,
        darko_probability:paired?quote.darko_probability:null};
    }
    if(!quote||quote.home_id!==game.home_id||quote.away_id!==game.away_id||quote.tipoff!==game.tipoff) return {...game,market:null};
    const retrospective=quote.kind==='retrospective';
    const probability=retrospective?game.darko?.win?.probability:quote.darko_probability;
    return {...game,market:{...quote,bookmaker:quote.bookmaker??'FanDuel',
      stale:!game.final&&(quote.stale||now-Date.parse(quote.source_retrieved_at??quote.captured_at)>(quote.bookmaker==='DraftKings'?600000:4200000))},
      comparison_probability:Number.isFinite(probability)?probability:null,
      comparable:!retrospective&&Number.isFinite(probability)&&Date.parse(quote.captured_at)<Date.parse(game.tipoff)};
  });
  return archive;
}

export async function captureMarket(db,bundle,date,now=Date.now()) {
  const started=Date.now();
  const schedule=await readCache(db,`schedule:${date}`),feed=await readCache(db,`darko:${date}`);
  if(!isFresh(schedule,600,now)) return;
  const key=`vegas-market:${date}`,previous=await readCache(db,key);
  const rows=new Map((previous?.data?.games??[]).map(row=>[row.game_id,row]));
  for(const game of schedule.data) {
    const observed=now+Math.max(0,Date.now()-started);
    if(!game.market||game.status!=='STATUS_SCHEDULED'||game.completed||game.season_type!==2||game.cup_final!==false||
      typeof game.neutral_site!=='boolean'||Date.parse(game.tipoff_utc)<=observed) continue;
    const prior=rows.get(game.game_id);
    if(prior&&(prior.home_id!==game.home_id||prior.away_id!==game.away_id)) continue;
    const prediction=darkoPrediction(bundle,game,feed,observed);
    if(!prediction.available) continue;
    rows.set(game.game_id,{...game.market,game_id:game.game_id,home_id:game.home_id,away_id:game.away_id,tipoff:game.tipoff_utc,
      home_probability:fairProbability(game.market.home_moneyline,game.market.away_moneyline),kind:'pregame',
      captured_at:new Date(observed).toISOString(),source_retrieved_at:schedule.retrieved_at,
      source_url:`https://www.espn.com/nba/game/_/gameId/${game.game_id}`,darko_probability:prediction.probability,
      darko_inputs:prediction.input_source});
  }
  if(rows.size) await writeCache(db,key,{date,games:[...rows.values()]},new Date(now).toISOString());
}

export function parseClosingMarket(payload,game,now=Date.now()) {
  const sides=payload?.header?.competitions?.[0]?.competitors;
  const status=payload?.header?.competitions?.[0]?.status?.type;
  if(String(payload?.header?.id)!==game.game_id||!Array.isArray(sides)||
    status?.completed!==true||status.name!=='STATUS_FINAL'||
    timestamp(payload.header.competitions[0].date)!==timestamp(game.tipoff)||
    ![['home',game.home_id],['away',game.away_id]].every(([side,id])=>sides.filter(row=>row.homeAway===side&&String(row.team?.id)===id).length===1))
    throw new Error('Closing-line game identity does not match.');
  const quote=parseMarketOdds(payload.pickcenter,game.home_id,game.away_id,true);
  if(!quote) throw new Error('No supported paired closing moneyline.');
  const closingHandicap=parseGameLines(payload.pickcenter,game.home_id,game.away_id)?.home_spread??null;
  return {...quote,closing_home_handicap:closingHandicap,game_id:game.game_id,home_id:game.home_id,away_id:game.away_id,tipoff:game.tipoff,
    home_probability:fairProbability(quote.home_moneyline,quote.away_moneyline),closing:true,
    source_url:`https://www.espn.com/nba/game/_/gameId/${game.game_id}`,source_retrieved_at:new Date(now).toISOString()};
}

export async function refreshClosingMarkets(db,bundle,today,{fetcher=fetch,now=Date.now()}={}) {
  const started=Date.now();
  const previous=new Date(Date.parse(today.slice(0,7)+'-01T00:00:00Z')-86400000).toISOString().slice(0,7);
  const months=[previous,today.slice(0,7)].filter(month=>month>=ARCHIVE_START.slice(0,7));
  const archives=await Promise.all(months.map(month=>readArchive(db,month,today,bundle,ARCHIVE_START)));
  const saved=await db.prepare('SELECT key,payload,attempted_at FROM cache WHERE key BETWEEN ? AND ?')
    .bind(`market-close:${months[0]}-01:`,`market-close:${today.slice(0,7)}-31:~`).all();
  const known=new Map(saved.results.map(row=>[row.key,row]));
  const pending=archives.flatMap(archive=>archive.games).filter(game=>{
    const row=known.get(`market-close:${game.date}:${game.game_id}`);
    return game.final&&!row?.payload&&!(now-Date.parse(row?.attempted_at)<3600000);
  }).slice(0,3);
  for(const game of pending) await refreshCache(db,`market-close:${game.date}:${game.game_id}`,3600,async()=>{
    const response=await fetcher(`https://site.api.espn.com/apis/site/v2/sports/basketball/nba/summary?event=${game.game_id}`,{signal:AbortSignal.timeout(15000)});
    if(!response.ok) throw new Error('Closing odds are unavailable.');
    return parseClosingMarket(await response.json(),game,now+Math.max(0,Date.now()-started));
  },{now});
}
