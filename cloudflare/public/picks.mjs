import {setupMoneylines} from './moneyline.mjs';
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

function renderPicks(data,{escape,logo,dateLabel}) {
  const root=document.getElementById('daily-picks'),status=document.getElementById('picks-status');
  const {winner,total,spread}=data.entries;
  const time=value=>new Intl.DateTimeFormat('en-US',{timeZone:'America/New_York',hour:'numeric',minute:'2-digit',timeZoneName:'short'}).format(new Date(value));
  const signed=value=>`${value>0?'+':value<0?'−':''}${Math.abs(value).toFixed(1)}`;
  const matchup=pick=>`${escape(pick.away)} at ${escape(pick.home)}`;
  const source=pick=>`<details class="pick-source"><summary>Line and source</summary><p>${escape(pick.quote.bookmaker)}${pick.quote.article?' Research article':''} · collected ${escape(time(pick.quote.retrieved_at))}${pick.quote.updated_at?` · article updated ${escape(time(pick.quote.updated_at))}`:''}. We don’t know when the bookmaker set these odds.</p>${safePickSource(pick.quote.source_url)?`<a href="${escape(pick.quote.source_url)}" target="_blank" rel="noopener noreferrer">View source</a>`:'<p>Source link unavailable.</p>'}</details>`;
  document.getElementById('picks-save-note').textContent=data.date===data.start?'Launch day: we save selections as valid estimates arrive. The winner can update until the day’s first scheduled tipoff; totals and spread stay fixed.':'Saving starts at noon New York time. The winner follows the highest available DARKO chance until the day’s first scheduled tipoff, then freezes. Totals and spread stay fixed once saved.';
  const empty=(title,message)=>`<article class="daily-pick is-empty"><h3>${title}</h3><p>${message}</p></article>`;
  status.textContent=`${dateLabel(data.date)} · Results include overtime.`;
  const condition=pick=>`<p class="pick-condition">${escape(pickCondition(pick))}</p>`;
  const saved=pick=>`<p class="feed-status">${pick.first_issued_at&&pick.first_issued_at!==pick.issued_at?'Updated':'Saved'} ${escape(time(pick.issued_at))}</p>`;
  const outcome=pick=>`<p class="daily-pick-result is-${pick.result.state}">${escape(pick.result.label)}${pick.result.state==='push'?' · Exact line match; neither correct nor incorrect.':''}${pick.result.home!==undefined?` · Final: ${escape(pick.away)} ${pick.result.away}–${pick.result.home} ${escape(pick.home)}`:''}</p>`;
  root.innerHTML=(winner?`<article class="daily-pick pick-winner"><div><h3>Top win chance</h3><div class="pick-team">${logo({home_id:winner[winner.side+'_id'],home_logo:winner[winner.side+'_logo']},'home')}<h4>${escape(winner[winner.side])}</h4></div><p class="pick-matchup">${matchup(winner)} · ${escape(time(winner.tipoff))}</p></div><div class="pick-winner-chance"><strong>${(winner.probability*100).toFixed(1)}%</strong><p>DARKO win chance</p></div><details class="pick-details"><summary>Pick details</summary>${saved(winner)}<p class="pick-explanation">Highest win chance among the ${winner.comparisons} available DARKO forecast${winner.comparisons===1?'':'s'} when saved.</p>${condition(winner)}<p class="feed-status">Ranks win chance; sportsbook prices and payouts are not compared.</p></details>${outcome(winner)}</article>`:
    empty('Top win chance',data.date===data.today?'No DARKO winner pick saved yet.':'No DARKO winner pick was saved for this date.'))+
    (total?`<article class="daily-pick"><h3>Total-points pick</h3><h4>${total.direction} ${total.quote.value.toFixed(1)}</h4><p class="pick-matchup">${matchup(total)} · ${escape(time(total.tipoff))}</p><p class="pick-compact">Team total: ${total.projection.toFixed(1)} · ${escape(total.quote.bookmaker)} line</p><details class="pick-details"><summary>Pick details</summary>${saved(total)}<dl class="pick-numbers"><div><dt>Team model total (both teams)</dt><dd>${total.projection.toFixed(1)}</dd></div><div><dt>${escape(total.quote.bookmaker)} combined-points line</dt><dd>${total.quote.value.toFixed(1)}</dd></div><div><dt>Model difference</dt><dd>${signed(total.delta)} points</dd></div></dl><p class="pick-explanation">The Team model projects ${total.gap.toFixed(1)} points ${total.direction==='Over'?'above':'below'} the line, the largest gap among ${total.comparisons} available comparison${total.comparisons===1?'':'s'} when saved.</p>${condition(total)}${source(total)}</details>${outcome(total)}</article>`:
    empty('Total-points pick',data.date===data.today?'No total-points pick saved yet.':'No total-points pick was saved for this date.'))+
    (spread?`<article class="daily-pick"><h3>Spread Spotlight</h3><div class="pick-team">${logo({home_id:spread[spread.side+'_id'],home_logo:spread[spread.side+'_logo']},'home')}<h4>${escape(spread[spread.side])} ${signed(spread.line)}</h4></div><p class="pick-matchup">${matchup(spread)} · ${escape(time(spread.tipoff))}</p><p class="pick-compact">DARKO cushion: ${spread.gap.toFixed(1)} points · ${escape(spread.quote.bookmaker)}</p><details class="pick-details"><summary>Pick details</summary>${saved(spread)}<dl class="pick-numbers"><div><dt>DARKO expects this team to</dt><dd>${spread.projection===0?'Finish level':`${spread.projection>0?'Win by':'Lose by'} ${Math.abs(spread.projection).toFixed(1)} points`}</dd></div><div><dt>${escape(spread.quote.bookmaker)} spread</dt><dd>${signed(spread.line)}</dd></div><div><dt>Projected cushion vs. spread</dt><dd>${spread.gap.toFixed(1)} points</dd></div></dl><p class="pick-explanation">Selected from ${spread.comparisons} available spread comparison${spread.comparisons===1?'':'s'}. Against the ${signed(spread.line)} line, the projected ${spread.projection<0?'loss':spread.projection>0?'win':'level score'} leaves a ${spread.gap.toFixed(1)}-point cushion. This compares points; it does not estimate how likely the spread pick is to be correct.</p>${condition(spread)}${source(spread)}</details>${outcome(spread)}</article>`:
    empty('Spread Spotlight',data.date===data.today?'No spread pick saved yet.':'No spread pick was saved for this date.'));
}

export function setupPicks({json,escape,logo,dateLabel}) {
  const date=document.getElementById('picks-date'),status=document.getElementById('picks-status'),root=document.getElementById('daily-picks');
  const moneylines=setupMoneylines({json,escape,safeSource:safePickSource});
  let loading=false,data,followingToday=true;
  async function refresh() {
    if(loading) return;
    loading=true;date.disabled=true;root.setAttribute('aria-busy','true');
    try {
      const next=await json(`/api/picks${!followingToday&&date.value?`?date=${encodeURIComponent(date.value)}`:''}`);
      data=next;date.min=next.start;date.max=next.today;date.value=next.date;
      renderPicks(next,{escape,logo,dateLabel});
      void moneylines.refresh(next.date===next.today);
    } catch {
      void moneylines.refresh(followingToday||data?.date===data?.today);
      if(data) {date.value=data.date;status.textContent='Could not refresh results. Showing the last loaded picks.';}
      else status.textContent='Picks are unavailable. Select Refresh to try again.';
    } finally {loading=false;date.disabled=false;root.removeAttribute('aria-busy');}
  }
  date.addEventListener('change',()=>{followingToday=false;refresh();});
  document.getElementById('picks-today').addEventListener('click',()=>{followingToday=true;date.value='';refresh();});
  return {refresh};
}
