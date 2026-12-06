import replay from '../../data/spread_cover_archive_replay.json' with {type:'json'};
import {coverSpread} from './spread-cover.mjs';

const keyFor=game=>'spread:v1:'+game.date+':'+game.game_id+':'+game.tipoff;

function archiveLine(game,snapshot,challenger) {
  if(game.season_type!==2||game.cup_final!==false||['STATUS_POSTPONED','STATUS_CANCELED'].includes(game.status)) return null;
  const historical=replay[game.game_id];
  let line,source,captured=null;
  if(snapshot) {
    const quote=snapshot.draftkings_quote,issue=Date.parse(snapshot.captured_at),tip=Date.parse(game.tipoff);
    const age=issue-Date.parse(quote?.source_retrieved_at),lead=tip-issue;
    if(snapshot.game_id!==game.game_id||snapshot.game_date!==game.date||snapshot.tipoff!==game.tipoff||
      snapshot.home_id!==game.home_id||snapshot.away_id!==game.away_id||
      !quote||quote.source_retrieved_at!==snapshot.schedule_retrieved_at||
      !(lead>=55*60000&&lead<=60*60000&&age>=0&&age<=600000)) return null;
    line=coverSpread(challenger?snapshot.darko_margin:snapshot.team_margin,{bookmaker:'DraftKings',home_spread:quote.home_spread,
      spread_moneylines:{home:quote.home_moneyline,away:quote.away_moneyline},spread_prices:quote.spread_prices},issue,challenger);
    captured=snapshot.captured_at;
    source=challenger?'challenger':'pregame';
  } else if(!challenger&&historical&&game.final&&historical.date===game.date&&Date.parse(historical.tipoff)===Date.parse(game.tipoff)&&
    historical.home_id===game.home_id&&historical.away_id===game.away_id) {
    line=historical;
    source='replay';
  }
  return line?{line,source,captured}:null;
}

function gradeLine(game,entry) {
  if(!entry?.line.side) return null;
  const {line,source,captured}=entry;
  const {model_home_handicap,book_home_handicap,side,price}=line;
  const final=game.final;
  const margin=final?(final.home-final.away+book_home_handicap)*(side==='home'?1:-1):null;
  const result=margin===null?'Pending':margin>0?'Covered':margin<0?'Missed':'Push';
  const units=margin===null||price==null?null:margin<0?-1:margin===0?0:price>0?price/100:100/-price;
  return {source,captured,model_home_handicap,book_home_handicap,gap:Math.abs(model_home_handicap-book_home_handicap),
    side,price,result,units};
}

export function archivedSpread(game,snapshot,challenger=false) {
  return gradeLine(game,archiveLine(game,snapshot,challenger));
}

export async function attachArchiveSpreads(db,games) {
  const keys=games.filter(game=>game.date>='2026-12-05').map(keyFor);
  const snapshots=new Map();
  if(keys.length) {
    const rows=await db.prepare('SELECT key,payload FROM cache WHERE key IN (SELECT value FROM json_each(?)) AND payload IS NOT NULL')
      .bind(JSON.stringify(keys)).all();
    for(const row of rows.results) snapshots.set(row.key,JSON.parse(row.payload));
  }
  for(const game of games) {
    const snapshot=snapshots.get(keyFor(game));
    const team=archiveLine(game,snapshot,false);
    game.spread_pick=gradeLine(game,team);
    if(snapshot && game.date>='2026-12-06') {
      const darko=archiveLine(game,snapshot,true);
      game.challenger_spread=gradeLine(game,darko);
      if(game.final && team && darko) game.pregame_margins={
        darko:-darko.line.model_home_handicap,team:-team.line.model_home_handicap,book:-team.line.book_home_handicap};
    }
  }
}
