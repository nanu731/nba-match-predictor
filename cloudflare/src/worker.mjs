import bundle from '../model.json' with {type:'json'};
import {nyDate} from './feeds.mjs';
import {readCache,isFresh} from './store.mjs';
import {predictMatchup} from './model.mjs';
import {readState,inferGame,refreshJob,validateComparison} from './service.mjs';

const JOBS={'*/15 * * * *':'schedule','2,17,32,47 * * * *':'results','4,19,34,49 * * * *':'news','7 10 * * *':'teams','9,24,39,54 * * * *':'availability'};
const response=(data,status=200)=>new Response(JSON.stringify(data),{status,headers:{'Content-Type':'application/json; charset=utf-8','Cache-Control':'no-store','X-Content-Type-Options':'nosniff'}});
const publicFeed=(row,ttl,now)=>({data:row?.data??null,retrieved_at:row?.retrieved_at??null,stale:!isFresh(row,ttl,now),error:row?.error?'Updates are unavailable.':null});
export default {
  async fetch(request,env) {
    const url=new URL(request.url),now=Date.now(),today=nyDate(new Date(now).toISOString());
    if (!url.pathname.startsWith('/api/')) return env.ASSETS.fetch(request);
    if(request.method!=='GET') return response({error:'Method not allowed.'},405);
    try {
      if(url.pathname==='/api/health') {
        const state=await readState(env.DB,bundle,today,now);
        return response({status:state.ready?'ready':'waiting-for-data',date:today});
      }
      if(url.pathname==='/api/today') {
        const [schedule,state]=await Promise.all([readCache(env.DB,`schedule:${today}`),readState(env.DB,bundle,today,now)]);
        const ready=isFresh(schedule,1200,now)&&state.ready;
        const games=(schedule?.data??[]).map(game=>({...game,prediction:inferGame(bundle,state.cached?.data,game,{now,ready,reason:state.reason})}));
        return response({date:today,inputs_updated_at:state.cached?.retrieved_at??null,server_time:new Date(now).toISOString(),schedule:{...publicFeed(schedule,1200,now),data:games},predictions_ready:ready});
      }
      if(url.pathname==='/api/context') {
        const [teams,availability,news]=await Promise.all(['teams','availability','news'].map(key=>readCache(env.DB,key)));
        return response({teams:publicFeed(teams,90000,now),availability:publicFeed(availability,90000,now),news:publicFeed(news,1200,now)});
      }
      if(url.pathname==='/api/compare') {
        const home=url.searchParams.get('home'),away=url.searchParams.get('away'),date=url.searchParams.get('date');
        validateComparison(home,away,date,today);
        const state=await readState(env.DB,bundle,today,now);
        if(!state.ready) return response({error:state.reason},503);
        return response({date,home_id:home,away_id:away,prediction:predictMatchup(bundle,date===today?state.cached.data.today:state.cached.data.future,home,away,date,false)});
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
