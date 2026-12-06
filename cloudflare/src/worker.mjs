import bundle from '../model.json' with {type:'json'};
import {nyDate,validDate} from './feeds.mjs';
import {readCache,isFresh} from './store.mjs';
import {verifyRefreshIdentity,publishDarkoRefresh,consumeRefreshToken} from './darko-refresh.mjs';
import {ARCHIVE_START,SAVED_FORECAST_START,REGULAR_SEASON_END,archiveMonth,readArchive} from './archive.mjs';
import {readArchiveCoverage,readGameEvidence,readArchiveMarketPairs} from './evidence.mjs';
import {readVegas,refreshVegas,captureMarket} from './vegas.mjs';
import {attachArchiveSpreads} from './archive-spreads.mjs';
import {coverSpread} from './spread-cover.mjs';
import {readMoneylines} from './moneyline.mjs';
import {readBetting} from './betting.mjs';
import {readUpsets} from './upset.mjs';
import {readDailyPicks,PICKS_START} from './picks.mjs';
import {SECURITY_HEADERS,API_CSP,requestGuard,readRefreshBody,RefreshBodyError} from './security.mjs';
import {withReportedInjuries,darkoPrediction} from './lineup.mjs';
import {readState,inferGame,blockReason,refreshJob,saveScheduledPredictions,addDays,validateComparison,parseRestOverride,compareWithRest} from './service.mjs';

const JOBS={'*/5 * * * *':'schedule','2,17,32,47 * * * *':'results','4,19,34,49 * * * *':'news','7 10 * * *':'teams','9,24,39,54 * * * *':'availability'};
const response=(data,status=200,headers={})=>new Response(JSON.stringify(data),{status,headers:{'Content-Type':'application/json; charset=utf-8','Cache-Control':'no-store',...SECURITY_HEADERS,'Content-Security-Policy':API_CSP,...headers}});
const publicFeed=(row,ttl,now)=>({data:row?.data??null,retrieved_at:row?.retrieved_at??null,stale:!isFresh(row,ttl,now),error:row?.error?'Updates are unavailable.':null});
export default {
  async fetch(request,env) {
    const url=new URL(request.url),now=Date.now(),today=nyDate(new Date(now).toISOString());
    if (!url.pathname.startsWith('/api/')) return env.ASSETS.fetch(request);
    const rejected=requestGuard(request,url,now);
    if(rejected) return response({error:rejected.message},rejected.status,rejected.headers);
    if(url.pathname==='/api/automation/darko') {
      if(!await verifyRefreshIdentity(request,now)) return response({error:'Workflow authentication required.'},401);
      if(request.method==='GET') return response({rating_snapshot:(await readCache(env.DB,'darko-ratings'))?.data??null});
      try {
        const input=await readRefreshBody(request);
        const observed=Date.now();
        if(!await consumeRefreshToken(env.DB,request,observed))
          return response({error:'Refresh authorization expired or was already used. Request a new workflow token.'},409);
        const result=await publishDarkoRefresh(env.DB,input,observed);
        const warnings=[];
        let vegas=null;
        for(const [name,task] of [
          ['sportsbook',async()=>{if(input.fanduel_article) vegas=await refreshVegas(env.DB,bundle,today,
            {article:input.fanduel_article,retrievedAt:input.fanduel_retrieved_at});}],
          ['archive',()=>saveScheduledPredictions(env.DB,bundle,today,Date.now())],
          ['market',()=>captureMarket(env.DB,bundle,today)]]) {
          try {await task();} catch(error) {warnings.push(name);console.error(`${name} after DARKO publication failed:`,error.message);}
        }
        return response({...result,warnings,vegas:vegas?{status:vegas.error?'unavailable':'updated',games:vegas.data?.games?.length??0}:null});
      } catch(error) {
        if(error instanceof RefreshBodyError) return response({error:error.message},error.status);
        console.error('DARKO refresh failed:',error.message);
        return response({error:'Refresh rejected. The last valid forecasts remain available.'},409);
      }
    }
    try {
      if(url.pathname==='/api/model') {
        // Display units: venue flag, 100 Elo points, one margin point, one day, B2B flag.
        const units=[1,4,15,7,1];
        return response({
          win:{method:bundle.win.method,weights:bundle.win.coefficients.map((value,i)=>value/bundle.win.scale[i]/units[i])},
          score:{method:bundle.score.method,margin_weights:bundle.score.margin_coefficients.map((value,i)=>value/bundle.score.difference_scale[i]/units[i]),
            total_slope:bundle.score.total_coefficients[1]/bundle.score.environment_scale,
            total_intercept:bundle.score.total_coefficients[0]-bundle.score.total_coefficients[1]*bundle.score.environment_mean/bundle.score.environment_scale}
        });
      }
      if(url.pathname==='/api/health') {
        const [state,schedule,darko]=await Promise.all([readState(env.DB,bundle,today,now),
          readCache(env.DB,`schedule:${today}`),readCache(env.DB,`darko:${today}`)]);
        const fresh=isFresh(schedule,1200,now);
        const games=fresh?(schedule.data??[]).filter(game=>!blockReason(game,now)):[];
        const available=games.filter(game=>darkoPrediction(bundle,game,darko,now).available).length;
        const feed=row=>({last_success:row?.retrieved_at??null,last_attempt:row?.attempted_at??null,failed:!!row?.error});
        return response({status:!fresh?'unavailable':!games.length?'idle':available===games.length&&state.ready?'ready':'degraded',
          date:today,schedule:{...feed(schedule),fresh},team:{...feed(state.cached),ready:fresh&&state.ready},
          darko:{...feed(darko),eligible_games:games.length,available_games:available}});
      }
      if(url.pathname==='/api/schedule') {
        const date=url.searchParams.get('date')??today;
        if(!validDate(date)||date<addDays(today,-1)||date>addDays(today,1))
          return response({error:'Choose yesterday, today or tomorrow.'},400);
        const cached=await readCache(env.DB,`schedule:${date}`);
        const keys=['game_id','game_date','tipoff_utc','home_id','away_id','home_team','away_team','home_score','away_score',
          'status','completed','period','overtime','season','season_type','neutral_site','cup_final',
          'home_abbreviation','away_abbreviation','home_color','away_color','home_logo','away_logo'];
        const data=Array.isArray(cached?.data)?cached.data.filter(game=>game?.game_date===date)
          .map(game=>Object.fromEntries(keys.filter(key=>Object.hasOwn(game,key)).map(key=>[key,game[key]]))):null;
        return response({date,today,server_time:new Date(now).toISOString(),schedule:{...publicFeed(cached,date===today?1200:3600,now),data}});
      }
      if(url.pathname==='/api/today') {
        const [schedule,state,availability,darko]=await Promise.all([readCache(env.DB,`schedule:${today}`),readState(env.DB,bundle,today,now),readCache(env.DB,'availability'),readCache(env.DB,`darko:${today}`)]);
        const ready=isFresh(schedule,1200,now)&&state.ready;
        const validUntil=ready?Math.min(...[state.cached.retrieved_at,...Object.values(state.cached.data.source_times)].map(Date.parse))+1200000:null;
        const games=(schedule?.data??[]).map(game=>{
          const prediction=inferGame(bundle,state.cached?.data,game,{now,ready,reason:state.reason});
          const lineup=isFresh(schedule,1200,now)&&!blockReason(game,now)?darkoPrediction(bundle,game,darko,now):null;
          const expires=Math.min(validUntil,Date.parse(schedule.retrieved_at)+600000,Date.parse(game.tipoff_utc));
          const spread=ready&&expires>now&&game.game_date===today&&nyDate(game.tipoff_utc)===today&&
            game.home_id&&game.away_id&&game.home_id!==game.away_id&&prediction.score?.available?
            coverSpread(prediction.score.margin,game.betting_lines,expires):null;
          return {...game,prediction,spread,injury_prediction:withReportedInjuries(prediction,game,availability,now),darko_prediction:lineup};
        });
        return response({date:today,inputs_updated_at:state.cached?.retrieved_at??null,team_valid_until:validUntil,server_time:new Date(now).toISOString(),schedule:{...publicFeed(schedule,1200,now),data:Array.isArray(schedule?.data)?games:null},predictions_ready:ready});
      }
      if(url.pathname==='/api/game') {
        const date=url.searchParams.get('date'),id=url.searchParams.get('game');
        if(!validDate(date)||date<ARCHIVE_START||date>today||!/^\d{1,20}$/.test(id??'')) return response({error:'Choose a recorded game and valid date.'},400);
        const archive=await readArchive(env.DB,date.slice(0,7),today,bundle);
        const game=archive.games.find(game=>game.game_id===id&&game.date===date&&game.season_type===2&&game.cup_final===false);
        if(!game) return response({error:'Saved game not found.'},404);
        return response(await readGameEvidence(env.DB,{...archive,games:[game]},id,bundle));
      }
      if(url.pathname==='/api/moneylines') return response(await readMoneylines(env.DB,bundle,today,now));
      if(url.pathname==='/api/betting') {
        const date=url.searchParams.get('date')??today;
        if(!validDate(date)||date<PICKS_START||date>today) return response({error:'Choose a valid past date or today.'},400);
        return response(await readBetting(env.DB,date,today,now));
      }
      if(url.pathname==='/api/picks') {
        const date=url.searchParams.get('date')??today;
        if(!validDate(date)||date<PICKS_START||date>today) return response({error:`Choose a date from ${PICKS_START} through today.`},400);
        return response(await readDailyPicks(env.DB,date,today,now));
      }
      if(url.pathname==='/api/context') {
        const [teams,availability,news]=await Promise.all(['teams','availability','news'].map(key=>readCache(env.DB,key)));
        return response({teams:publicFeed(teams,90000,now),availability:publicFeed(availability,90000,now),news:publicFeed(news,1200,now)});
      }
      if(url.pathname==='/api/archive'||url.pathname==='/api/vegas'||url.pathname==='/api/upsets') {
        const start=url.pathname==='/api/archive'?ARCHIVE_START:SAVED_FORECAST_START;
        const month=archiveMonth(url.searchParams.get('month'),today,start);
        if(!month) return response({error:`Choose a month from ${start.slice(0,7)} through the latest available month.`},400);
        if(url.pathname==='/api/upsets') {
          const state=await readState(env.DB,bundle,today,now);
          return response(await readUpsets(env.DB,month,today,bundle,now,{state,infer:(game,observed)=>
            inferGame(bundle,state.cached?.data,game,{now:observed,ready:state.ready,reason:state.reason})}));
        }
        if(url.pathname==='/api/vegas') return response(await readVegas(env.DB,month,today,bundle));
        const archive=await readArchive(env.DB,month,today,bundle);
        archive.games=archive.games.filter(game=>game.season_type===2&&game.cup_final===false&&game.date<=REGULAR_SEASON_END);
        const [coverage,pairs]=await Promise.all([readArchiveCoverage(env.DB,archive),readArchiveMarketPairs(env.DB,archive),attachArchiveSpreads(env.DB,archive.games)]);
        archive.coverage=coverage;
        for(const game of archive.games) game.market_pair=pairs[game.game_id]??null;
        return response(archive);
      }
      if(url.pathname==='/api/compare') {
        const home=url.searchParams.get('home'),away=url.searchParams.get('away'),date=url.searchParams.get('date');
        validateComparison(home,away,date,today);
        if(['home_rest','away_rest'].some(key=>url.searchParams.getAll(key).length>1)||['home_b2b','away_b2b'].some(key=>url.searchParams.has(key)))
          throw new Error('Choose one days-since-last-game value per team; back-to-back status follows automatically.');
        const overrides={home:parseRestOverride(url.searchParams.get('home_rest')),away:parseRestOverride(url.searchParams.get('away_rest'))};
        const state=await readState(env.DB,bundle,today,now);
        if(!state.ready) return response({error:state.reason},503);
        return response({date,home_id:home,away_id:away,...compareWithRest(bundle,date===today?state.cached.data.today:state.cached.data.future,home,away,date,overrides)});
      }
      return response({error:'Not found.'},404);
    } catch(error) {
      console.error('Request unavailable:',error.message);
      return response({error:url.pathname==='/api/compare'&&/Choose /.test(error.message)?error.message:'Data is unavailable right now. Try Refresh.'},url.pathname==='/api/compare'&&/Choose /.test(error.message)?400:503);
    }
  },
  async scheduled(event,env,ctx) {
    const job=JOBS[event.cron];
    ctx.waitUntil(refreshJob(env.DB,bundle,job).catch(error=>console.error(`Refresh ${job} failed:`,error.message)));
  }
};
