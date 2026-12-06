import {isFresh,readCache} from './store.mjs';
import {darkoPrediction} from './lineup.mjs';
import {impliedProbability} from './vegas.mjs';

export const MONEYLINE_BOOKS=['FanDuel','DraftKings','Caesars'];
export function moneylineValue(probability,odds) {
  if(!Number.isFinite(probability)||probability<0||probability>1) throw new Error('Invalid win probability.');
  const breakeven=impliedProbability(odds);
  // Use the offered payout, including the book's margin, rather than a de-vigged price.
  const expected_return=probability/breakeven-1;
  return {odds,breakeven,edge:probability-breakeven,expected_return,
    verdict:Math.abs(expected_return)<1e-10?'break_even':expected_return>0?'positive':'negative'};
}

export function moneylineComparisons(games,{date,now,schedule,fanduel,multiBook}) {
  if(!isFresh(schedule,600,now)) return [];
  const fresh=(stamp,ttl)=>Number.isFinite(Date.parse(stamp))&&Date.parse(stamp)<=now&&now-Date.parse(stamp)<ttl;
  return games.filter(game=>game.game_date===date&&game.status==='STATUS_SCHEDULED'&&game.completed===false&&
    game.season_type===2&&game.cup_final===false&&Date.parse(game.tipoff_utc)>now).map(game=>{
    const prediction=game.darko_prediction,p=prediction?.probability;
    const available=typeof game.neutral_site==='boolean'&&prediction?.available&&Number.isFinite(p)&&p>=0&&p<=1&&prediction.valid_until>now;
    const valid_until=Math.min(Date.parse(game.tipoff_utc),Date.parse(schedule.retrieved_at)+600000,
      available?prediction.valid_until:Infinity);
    const quotes={FanDuel:null,DraftKings:null,Caesars:null};
    const fd=isFresh(fanduel,4200,now)?fanduel.data.games?.find(row=>row.game_id===game.game_id&&
      row.home_id===game.home_id&&row.away_id===game.away_id&&row.tipoff===game.tipoff_utc&&row.kind==='pregame'&&
      fresh(row.updated_at,4200000)&&fresh(row.source_retrieved_at,4200000)):null;
    const collected=isFresh(multiBook,600,now)?(multiBook.data.games??[]).filter(row=>row.game_id===game.game_id&&
      row.home_id===game.home_id&&row.away_id===game.away_id&&row.tipoff===game.tipoff_utc&&MONEYLINE_BOOKS.includes(row.bookmaker)&&
      fresh(row.source_retrieved_at,600000)):[];
    const candidates=[fd?{...fd,bookmaker:'FanDuel',article:true,retrieved_at:fd.source_retrieved_at,
      valid_until:Math.min(valid_until,Date.parse(fd.updated_at)+4200000,Date.parse(fd.source_retrieved_at)+4200000)}:null,
      game.market?.bookmaker==='DraftKings'?{...game.market,article:false,retrieved_at:schedule.retrieved_at,
        source_url:`https://www.espn.com/nba/game/_/gameId/${game.game_id}`,valid_until}:null,
      ...collected.map(quote=>({...quote,article:false,retrieved_at:quote.source_retrieved_at,
        valid_until:Math.min(valid_until,Date.parse(quote.source_retrieved_at)+600000)}))];
    for(const quote of candidates.filter(Boolean)) {
      try {
        // Reject the complete pair if either price is malformed.
        impliedProbability(quote.home_moneyline);impliedProbability(quote.away_moneyline);
        const prior=quotes[quote.bookmaker];
        if(prior&&Date.parse(prior.updated_at??prior.retrieved_at)>Date.parse(quote.updated_at??quote.retrieved_at)) continue;
        quotes[quote.bookmaker]={bookmaker:quote.bookmaker,article:quote.article,retrieved_at:quote.retrieved_at,
          updated_at:quote.updated_at??null,source_url:quote.source_url,valid_until:quote.valid_until,
          home:available?moneylineValue(p,quote.home_moneyline):{odds:quote.home_moneyline},
          away:available?moneylineValue(1-p,quote.away_moneyline):{odds:quote.away_moneyline}};
      } catch { /* Invalid source prices never become a value claim. */ }
    }
    return {game_id:game.game_id,home_id:game.home_id,away_id:game.away_id,home:game.home_team,away:game.away_team,tipoff:game.tipoff_utc,
      probability:available?p:null,input_source:available?prediction.input_source??null:null,minute_assumptions:available?prediction.minute_assumptions??[]:[],valid_until,quotes};
  });
}

export async function readMoneylines(db,bundle,date,now=Date.now()) {
  const [schedule,darko,fanduel,multiBook]=await Promise.all([`schedule:${date}`,`darko:${date}`,`vegas:${date}`,`moneyline-feed:${date}`].map(key=>readCache(db,key)));
  const games=(schedule?.data??[]).map(game=>({...game,darko_prediction:darkoPrediction(bundle,game,darko,now)}));
  return {date,server_time:new Date(now).toISOString(),schedule_fresh:isFresh(schedule,600,now),books:MONEYLINE_BOOKS,
    games:moneylineComparisons(games,{date,now,schedule,fanduel,multiBook})};
}
