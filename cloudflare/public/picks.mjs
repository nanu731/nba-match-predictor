function renderPicks(data,{escape,logo,dateLabel}) {
  const root=document.getElementById('daily-picks'),status=document.getElementById('picks-status');
  const {winner,total,spread}=data.entries;
  const time=value=>new Intl.DateTimeFormat('en-US',{timeZone:'America/New_York',hour:'numeric',minute:'2-digit',timeZoneName:'short'}).format(new Date(value));
  const signed=value=>`${value>0?'+':value<0?'−':''}${Math.abs(value).toFixed(1)}`;
  const matchup=pick=>`${escape(pick.away)} at ${escape(pick.home)}`;
  const source=pick=>`<details class="pick-source"><summary>Line and source</summary><p>${escape(pick.quote.bookmaker)}${pick.quote.article?' Research article':''} · collected ${escape(time(pick.quote.retrieved_at))}${pick.quote.updated_at?` · article updated ${escape(time(pick.quote.updated_at))}`:''}. The source does not give the bookmaker’s quote time.</p><a href="${escape(pick.quote.source_url)}" target="_blank" rel="noopener noreferrer">View source</a></details>`;
  const empty=(title,message)=>`<article class="daily-pick is-empty"><h3>${title}</h3><p>${message}</p></article>`;
  status.textContent=`${dateLabel(data.date)} · Picks stay fixed after saving. Results include overtime.`;
  const outcome=pick=>`<p class="feed-status">Saved ${escape(time(pick.issued_at))}</p><p class="daily-pick-result is-${pick.result.state}">${escape(pick.result.label)}${pick.result.home!==undefined?` · Final: ${escape(pick.away)} ${pick.result.away}–${pick.result.home} ${escape(pick.home)}`:''}</p>`;
  root.innerHTML=(winner?`<article class="daily-pick pick-winner"><div><h3>Top win chance</h3><div class="pick-team">${logo({home_id:winner[winner.side+'_id'],home_logo:winner[winner.side+'_logo']},'home')}<h4>${escape(winner[winner.side])}</h4></div><p class="pick-matchup">${matchup(winner)} · ${escape(time(winner.tipoff))}</p></div><div class="pick-winner-chance"><strong>${(winner.probability*100).toFixed(1)}%</strong><p>DARKO win chance</p></div><p class="pick-explanation">Highest win chance among the ${winner.comparisons} available DARKO forecast${winner.comparisons===1?'':'s'} when saved.</p>${outcome(winner)}</article>`:
    empty('Top win chance','No DARKO winner pick saved for this date.'))+
    (total?`<article class="daily-pick"><h3>Total-points pick</h3><h4>${total.direction} ${total.quote.value.toFixed(1)}</h4><p class="pick-matchup">${matchup(total)} · ${escape(time(total.tipoff))}</p><dl class="pick-numbers"><div><dt>Team projected total</dt><dd>${total.projection.toFixed(1)}</dd></div><div><dt>${escape(total.quote.bookmaker)} total</dt><dd>${total.quote.value.toFixed(1)}</dd></div><div><dt>Model difference</dt><dd>${signed(total.delta)} points</dd></div></dl><p class="pick-explanation">The largest total-points gap among ${total.comparisons} available comparison${total.comparisons===1?'':'s'} when saved. The Team projection is ${total.gap.toFixed(1)} points ${total.direction==='Over'?'above':'below'} the line.</p>${outcome(total)}${source(total)}</article>`:
    empty('Total-points pick','No total-points pick saved for this date.'))+
    (spread?`<article class="daily-pick"><h3>Spread Spotlight</h3><div class="pick-team">${logo({home_id:spread[spread.side+'_id'],home_logo:spread[spread.side+'_logo']},'home')}<h4>${escape(spread[spread.side])} ${signed(spread.line)}</h4></div><p class="pick-matchup">${matchup(spread)} · ${escape(time(spread.tipoff))}</p><dl class="pick-numbers"><div><dt>DARKO expects this team to</dt><dd>${spread.projection>0?'Win by':spread.projection<0?'Lose by':'Tie at'} ${Math.abs(spread.projection).toFixed(1)}</dd></div><div><dt>${escape(spread.quote.bookmaker)} spread</dt><dd>${signed(spread.line)}</dd></div><div><dt>Margin advantage</dt><dd>${spread.gap.toFixed(1)} points</dd></div></dl><p class="pick-explanation">The largest projected margin advantage among ${spread.comparisons} available comparison${spread.comparisons===1?'':'s'} when saved. This ranks the points gap, not the probability of covering.</p>${outcome(spread)}${source(spread)}</article>`:
    empty('Spread Spotlight','No spread pick saved for this date.'));
}

export function setupPicks({json,escape,logo,dateLabel}) {
  const date=document.getElementById('picks-date'),status=document.getElementById('picks-status'),root=document.getElementById('daily-picks');
  let loading=false,data,followingToday=true;
  async function refresh() {
    if(loading) return;
    loading=true;date.disabled=true;root.setAttribute('aria-busy','true');
    try {
      const next=await json(`/api/picks${!followingToday&&date.value?`?date=${encodeURIComponent(date.value)}`:''}`);
      data=next;date.min=next.start;date.max=next.today;date.value=next.date;
      renderPicks(next,{escape,logo,dateLabel});
    } catch {
      if(data) {date.value=data.date;status.textContent='Could not refresh results. Showing the last loaded picks.';}
      else status.textContent='Picks are unavailable. Select Refresh to try again.';
    } finally {loading=false;date.disabled=false;root.removeAttribute('aria-busy');}
  }
  date.addEventListener('change',()=>{followingToday=false;refresh();});
  document.getElementById('picks-today').addEventListener('click',()=>{followingToday=true;date.value='';refresh();});
  return {refresh};
}
