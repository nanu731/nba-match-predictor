import {isFresh,readCache} from './store.mjs';

// Line gaps rank disagreement in points; they are not calibrated cover probabilities.
export function dailyPicks(games,{date,now,schedule,teamValidUntil,fanduel}) {
  const result={winner:[],total:[],spread:[],spreadSnapshots:[],games:0,lock_at:null,slate_started:false};
  if(!isFresh(schedule,600,now)) return result;
  const time=value=>Date.parse(value);
  const slate=games.filter(game=>game.game_date===date&&game.season_type===2&&game.cup_final===false&&
    !['STATUS_CANCELED','STATUS_POSTPONED'].includes(game.status)&&Number.isFinite(time(game.tipoff_utc)));
  if(slate.length) result.lock_at=new Date(Math.min(...slate.map(game=>time(game.tipoff_utc)))).toISOString();
  result.slate_started=slate.some(game=>game.completed||time(game.tipoff_utc)<=now||
    !['STATUS_SCHEDULED','STATUS_DELAYED'].includes(game.status));
  const fresh=value=>Number.isFinite(time(value))&&time(value)<=now;
  for(const game of games) {
    const tip=time(game.tipoff_utc);
    if(game.game_date!==date||game.status!=='STATUS_SCHEDULED'||game.completed!==false||tip<=now||
       !Number.isFinite(tip)||game.season_type!==2||game.cup_final!==false) continue;
    result.games++;
    const base={game_id:game.game_id,home:game.home_team,away:game.away_team,home_id:game.home_id,away_id:game.away_id,
      home_logo:game.home_logo,away_logo:game.away_logo,tipoff:game.tipoff_utc};
    const darko=game.darko_prediction,p=darko?.probability;
    const darkoReady=darko?.available&&Number.isFinite(p)&&p>=0&&p<=1&&darko.valid_until>now;
    const until=Math.min(tip,time(schedule.retrieved_at)+600000);
    if(darkoReady&&p!==.5) result.winner.push({...base,side:p>.5?'home':'away',probability:Math.max(p,1-p),
      valid_until:Math.min(until,darko.valid_until)});
    const fd=isFresh(fanduel,4200,now)?fanduel.data.games?.find(row=>row.game_id===game.game_id&&
      row.home_id===game.home_id&&row.away_id===game.away_id&&row.tipoff===game.tipoff_utc&&row.kind==='pregame'&&
      fresh(row.updated_at)&&now-time(row.updated_at)<=4200000&&fresh(row.source_retrieved_at)&&now-time(row.source_retrieved_at)<=4200000):null;
    const quote=field=>{
      if(Number.isFinite(fd?.[field])) return {value:fd[field],bookmaker:'FanDuel',article:true,
        source_url:fd.source_url,retrieved_at:fd.source_retrieved_at,updated_at:fd.updated_at,
        valid_until:Math.min(until,time(fd.updated_at)+4200000,time(fd.source_retrieved_at)+4200000)};
      const line=game.betting_lines;
      return Number.isFinite(line?.[field])?{value:line[field],bookmaker:line.bookmaker,article:false,
        source_url:`https://www.espn.com/nba/game/_/gameId/${game.game_id}`,retrieved_at:schedule.retrieved_at,
        updated_at:null,valid_until:until}:null;
    };
    const total=quote('total'),score=game.prediction?.score;
    if(total&&total.value>=100&&total.value<=400&&score?.available&&Number.isFinite(score.total)&&teamValidUntil>now) {
      const delta=score.total-total.value;
      if(Math.abs(delta)>1e-9) result.total.push({...base,quote:total,projection:score.total,delta,
        direction:delta>0?'Over':'Under',gap:Math.abs(delta),valid_until:Math.min(total.valid_until,teamValidUntil)});
    }
    const spread=quote('home_spread'),margin=darko?.score?.margin;
    // Freeze all eligible matchups, including exact agreement and games with missing inputs.
    if(tip-now>=55*60000&&tip-now<=60*60000) {
      const line=spread&&Math.abs(spread.value)<=60&&Number.isInteger(spread.value*2)&&spread.valid_until>now?spread:null;
      const dk=game.betting_lines;
      const draftkings=dk?.bookmaker==='DraftKings'&&Number.isFinite(dk.home_spread)&&Math.abs(dk.home_spread)<=60&&
        Number.isInteger(dk.home_spread*2)&&until>now?{home_spread:dk.home_spread,home_moneyline:dk.spread_moneylines?.home??null,
          away_moneyline:dk.spread_moneylines?.away??null,spread_prices:dk.spread_prices??null,
          source_retrieved_at:schedule.retrieved_at}:null;
      result.spreadSnapshots.push({game_date:date,game_id:game.game_id,tipoff:game.tipoff_utc,
        home_id:game.home_id,away_id:game.away_id,captured_at:new Date(now).toISOString(),schedule_retrieved_at:schedule.retrieved_at,
        home_spread:line?.value??null,bookmaker:line?.bookmaker??null,source_url:line?.source_url??null,
        spread_prices:line?.bookmaker==='DraftKings'&&!line.article?(game.betting_lines?.spread_prices??null):null,
        draftkings_quote:draftkings,
        source_retrieved_at:line?.retrieved_at??null,source_updated_at:line?.updated_at??null,
        team_model_id:score?.model_id??null,darko_model_id:darko?.model_id??null,
        team_margin:score?.available&&teamValidUntil>now&&Number.isFinite(score.margin)?score.margin:null,
        darko_margin:darkoReady&&darko.score?.available&&Number.isFinite(margin)?margin:null});
    }
    if(spread&&Math.abs(spread.value)<=60&&darkoReady&&darko.score?.available&&Number.isFinite(margin)) {
      const delta=margin+spread.value;
      if(Math.abs(delta)>1e-9) result.spread.push({...base,quote:spread,side:delta>0?'home':'away',
        line:delta>0?spread.value:-spread.value,margin,projection:delta>0?margin:-margin,gap:Math.abs(delta),
        valid_until:Math.min(spread.valid_until,darko.valid_until)});
    }
  }
  const order=key=>(a,b)=>b[key]-a[key]||a.tipoff.localeCompare(b.tipoff)||a.game_id.localeCompare(b.game_id);
  result.winner.sort(order('probability'));result.total.sort(order('gap'));result.spread.sort(order('gap'));
  return result;
}

export async function recordSpreadSnapshots(db,snapshots) {
  for(const row of snapshots) {
    const key=`spread:v1:${row.game_date}:${row.game_id}:${row.tipoff}`;
    await db.prepare(`INSERT OR IGNORE INTO cache(key,payload,retrieved_at,attempted_at,error)
      SELECT ?,?,?,?,NULL WHERE julianday('now') BETWEEN julianday(?,'-60 minutes') AND julianday(?,'-55 minutes')`)
      .bind(key,JSON.stringify(row),row.captured_at,row.captured_at,row.tipoff,row.tipoff).run();
  }
}

export const PICKS_START='2026-11-08';
const categories=['winner','total','spread'];
export async function recordDailyPicks(db,picks,date,now=Date.now()) {
  const hour=Number(new Intl.DateTimeFormat('en-US',{timeZone:'America/New_York',hour:'2-digit',hourCycle:'h23'}).format(new Date(now)));
  if(date<PICKS_START||(date!==PICKS_START&&hour<12)) return;
  for(const category of categories) {
    const pick=picks[category]?.find(row=>row.valid_until>now&&Date.parse(row.tipoff)>now);
    if(!pick) continue;
    const stamp=new Date(now).toISOString(),key=`daily-pick:v1:${date}:${category}`;
    const previous=category==='winner'?await readCache(db,key):null;
    const deadline=category==='winner'?Math.min(Date.parse(picks.lock_at),Date.parse(previous?.data?.lock_at??picks.lock_at)):Infinity;
    if(category==='winner'&&(picks.slate_started||!Number.isFinite(deadline)||deadline<=now)) continue;
    const next={...pick,issued_at:stamp,category,comparisons:picks[category].length};
    if(category==='winner') {
      next.lock_at=new Date(deadline).toISOString();
      next.first_issued_at=previous?.data?.first_issued_at??previous?.data?.issued_at??stamp;
    }
    if(previous?.data) {
      const old=previous.data;
      if(old.lock_at===next.lock_at&&old.game_id===pick.game_id&&old.side===pick.side&&Math.abs(old.probability-pick.probability)<1e-12) continue;
      // Archive the prior selection and replace it atomically, only before the earliest tipoff.
      await db.prepare(`WITH allowed AS MATERIALIZED (
          SELECT (SELECT retrieved_at FROM cache WHERE key=?) IS ? AS ok
        ), changes(key,payload) AS (
          SELECT ?,? FROM allowed WHERE ok
          UNION ALL SELECT ?||lower(hex(randomblob(16))),? FROM allowed WHERE ok
        )
        INSERT INTO cache(key,payload,retrieved_at,attempted_at,error)
        SELECT key,payload,?,?,NULL FROM changes
        WHERE julianday(?)>julianday('now') AND julianday(?)>julianday('now') AND julianday(?)>julianday('now')
        ON CONFLICT(key) DO UPDATE SET payload=excluded.payload,retrieved_at=excluded.retrieved_at,
          attempted_at=excluded.attempted_at,error=NULL WHERE cache.key=?`)
        .bind(key,previous.retrieved_at,key,JSON.stringify(next),`daily-pick-revision:v1:${date}:winner:`,JSON.stringify(old),
          stamp,stamp,pick.tipoff,new Date(pick.valid_until).toISOString(),next.lock_at,key).run();
    } else {
      await db.prepare(`INSERT OR IGNORE INTO cache(key,payload,retrieved_at,attempted_at,error)
        SELECT ?,?,?,?,NULL WHERE julianday(?)>julianday('now') AND julianday(?)>julianday('now')
          AND (? IS NULL OR julianday(?)>julianday('now'))`)
        .bind(key,JSON.stringify(next),stamp,stamp,pick.tipoff,new Date(pick.valid_until).toISOString(),
          next.lock_at??null,next.lock_at??null).run();
    }
  }
}

export function gradePick(pick,game) {
  if(!game) return {state:'pending',label:'Awaiting result'};
  if(game.home_id!==pick.home_id||game.away_id!==pick.away_id||game.tipoff_utc!==pick.tipoff)
    return {state:'ungraded',label:'Not graded: schedule changed'};
  if(['STATUS_CANCELED','STATUS_POSTPONED'].includes(game.status)) return {state:'ungraded',label:'Not graded: game canceled or postponed'};
  if(game.status!=='STATUS_FINAL'||!game.completed||![game.home_score,game.away_score].every(Number.isInteger)||game.home_score===game.away_score)
    return {state:'pending',label:'Awaiting final score'};
  const homeMargin=game.home_score-game.away_score;
  const difference=pick.category==='winner'?(pick.side==='home'?homeMargin:-homeMargin):
    pick.category==='total'?(game.home_score+game.away_score-pick.quote.value)*(pick.direction==='Over'?1:-1):
    (pick.side==='home'?homeMargin:-homeMargin)+pick.line;
  const state=difference===0?'push':difference>0?'correct':'incorrect';
  return {state,label:state==='push'?'Push':state==='correct'?'✓ Correct':'✗ Incorrect',home:game.home_score,away:game.away_score,
    actual_total:game.home_score+game.away_score,actual_margin:homeMargin};
}

export async function readDailyPicks(db,date,today,now=Date.now()) {
  const entries={};
  for(const category of categories) {
    const saved=await readCache(db,`daily-pick:v1:${date}:${category}`),pick=saved?.data;
    if(!pick) {entries[category]=null;continue;}
    const final=await db.prepare('SELECT payload FROM results WHERE game_id=?').bind(pick.game_id).first();
    const observed=await db.prepare('SELECT result,status,tipoff_utc,home_id,away_id FROM observed_games WHERE game_id=? ORDER BY last_seen_at DESC LIMIT 1').bind(pick.game_id).first();
    const game=final?JSON.parse(final.payload):observed?.result?JSON.parse(observed.result):observed;
    entries[category]={...pick,result:gradePick(pick,game)};
  }
  return {date,today,start:PICKS_START,server_time:new Date(now).toISOString(),entries};
}
