import {setupMoneylines} from './moneyline.mjs';
import {setupBetting} from './betting.mjs';
export const safePickSource=value=>typeof value==='string'&&/^https:\/\/(www\.fanduel\.com\/research\/nba-predictions-odds-\d+-\d+-\d{4}|www\.espn\.com\/nba\/game\/_\/gameId\/\d+|www\.scoredy\.com\/game\/nba-[a-z0-9-]+)$/.test(value);

export function pickCondition(pick) {
  const points=value=>String(Number(Math.abs(value).toFixed(1)));
  if(pick.category==='winner') return 'Correct if this team wins.';
  if(pick.category==='total') return `Correct if the teams score ${pick.direction==='Over'?'more':'fewer'} than ${points(pick.quote.value)} points combined.`+
    (Number.isInteger(pick.quote.value)?` Exactly ${points(pick.quote.value)} is a push.`:'');
  const line=pick.line,limit=Math.ceil(line)-1;
  const condition=line>0&&limit>0?`Correct if this team wins or loses by ${limit} points or fewer.`:
    line<0?`Correct if this team wins by more than ${points(line)} points.`:`Correct if this team wins.`;
  return condition+(line!==0&&Number.isInteger(line)?` A ${points(line)}-point ${line>0?'loss':'win'} is a push.`:'');
}

export function setupPicks({json,escape}) {
  const date=document.getElementById('picks-date'),status=document.getElementById('picks-status');
  const moneylines=setupMoneylines({json,escape,safeSource:safePickSource});
  const betting=setupBetting({json,escape});
  let followingToday=true,request=0;
  async function refresh() {
    const id=++request;
    date.disabled=true;
    void moneylines.refresh(followingToday);
    try {
      const next=await betting.refresh(followingToday?undefined:date.value);
      if(id!==request) return;
      if(!next) {status.textContent='Paper decisions could not be refreshed.';return;}
      if(!followingToday) void moneylines.refresh(next.date===next.today);
      date.min=next.start_date;date.max=next.today;date.value=next.date;
      status.textContent=`${next.date} · Saved paper decisions. Results include overtime.`;
    } finally {if(id===request) date.disabled=false;}
  }
  date.addEventListener('change',()=>{followingToday=false;status.textContent=`${date.value} · Loading saved paper decisions…`;refresh();});
  document.getElementById('picks-today').addEventListener('click',()=>{followingToday=true;date.value='';status.textContent='Loading today’s paper decisions…';refresh();});
  async function openView(route) {followingToday=!route.date;if(route.date) date.value=route.date;await refresh();}
  return {refresh,openView};
}
