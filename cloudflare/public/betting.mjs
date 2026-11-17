const validDate=value=>typeof value==='string'&&/^\d{4}-\d{2}-\d{2}$/.test(value)&&Number.isFinite(Date.parse(value))&&new Date(value).toISOString().slice(0,10)===value;
const number=(value,digits=0)=>Number.isFinite(value)?value.toFixed(digits):'Unavailable';
const units=value=>Number.isFinite(value)?`${value>0?'+':''}${value.toFixed(2)} units`:'Unavailable';
const timestamp=value=>Number.isFinite(Date.parse(value))?new Intl.DateTimeFormat('en-US',{timeZone:'America/New_York',month:'short',day:'numeric',hour:'numeric',minute:'2-digit',timeZoneName:'short'}).format(new Date(value)):'Time unavailable';

export function setupBetting({json,escape}) {
  const root=document.getElementById('betting-games'),status=document.getElementById('betting-status'),learning=document.getElementById('betting-learning'),summary=document.getElementById('betting-summary'),details=document.getElementById('betting-policy-details');
  let request=0,data=null;
  function render(next) {
    const phase=next.learning,stats=next.summary;
    const labels={collecting:'Collecting evidence',evaluating:'Testing a candidate',active:'Active simulated picks'};
    learning.innerHTML=`<h4>${labels[phase.phase]}</h4><p>${phase.phase==='collecting'?`${number(phase.training_games)} / ${number(phase.minimum_training_games)} completed games with usable data collected. Next: a fixed 28-day test before any candidate can become active.`:
      `${number(phase.training_games)} training games · ${phase.phase==='evaluating'?'Candidate fixed for a 28-day test.':'Active policy fixed while new candidates are tested.'}`}</p>
      ${phase.phase==='collecting'?`<p class="feed-status">Enough data to train does not prove profitability.</p>`:''}`;
    details.innerHTML=`<p>Updated ${escape(timestamp(next.server_time))}.${phase.model_version?` Policy ${escape(phase.model_version)}${phase.trained_at?` · trained ${escape(timestamp(phase.trained_at))}`:''}.`:''}${phase.trial_ends_at?` Current test ends ${escape(timestamp(phase.trial_ends_at))}.`:''}</p>${phase.reason?`<p>${escape(phase.reason)}</p>`:''}${phase.last_review?.reason?`<p>Last review: ${escape(phase.last_review.reason)}</p>`:''}`;
    const coverage=next.coverage;
    if(coverage) details.innerHTML+=`<h4>Collection coverage · selected date</h4><p>${coverage.known_schedule_games??'Unknown'} scheduled · ${coverage.recorded_games} recorded · ${coverage.on_time_games} captured on time · ${coverage.darko_games} with DARKO · ${coverage.paired_books_games} with two usable books · ${coverage.eligible_games} eligible · ${coverage.settled_eligible_games} eligible with finals.</p><p class="feed-status">These groups overlap. ${Object.entries(coverage.overlapping_failures).map(([key,value])=>`${escape(key.replaceAll('_',' '))}: ${value}`).join(' · ')}.</p>`;
    summary.innerHTML=[['Net paper profit',units(stats.profit_units)],['Settled / selected',`${number(stats.settled)} / ${number(stats.selections)}`],['Wins / losses / voids',`${number(stats.wins)} / ${number(stats.losses)} / ${number(stats.voids)}`],['Settled stakes',`${number(stats.staked_units,1)} units`],['Yield',Number.isFinite(stats.yield)?`${(stats.yield*100).toFixed(1)}%`:'Not available yet'],['Pending',number(stats.pending)]].map(([label,value])=>`<div><dt>${label}</dt><dd>${value}</dd></div>`).join('');
    document.getElementById('betting-record').open=stats.selections>0;
    const candidates=next.games.filter(game=>game.decision?.action==='paper_candidate');
    status.textContent=`${next.date} · ${next.date<next.start_date?`Paper tracking starts ${next.start_date}.`:candidates.length?`${candidates.length} saved paper selection${candidates.length===1?'':'s'}.`:'No simulated bets selected for this date.'}`;
    const card=game=>{
      const decision=game.decision,picked=decision.action==='paper_candidate',settlement=game.settlement??{};
      const result={won:'Won',lost:'Lost',void:'Void',pending:'Pending result'}[settlement.status]??'Pending result';
      const team=['home','away'].includes(decision.side)?game[decision.side]:'Team unavailable';
      const price=Number.isFinite(decision.odds)?`${decision.odds>0?'+':''}${decision.odds}`:'Unavailable';
      return `<article class="betting-game"><h4>${escape(game.away)} at ${escape(game.home)}</h4><p class="feed-status">Scheduled ${escape(timestamp(game.tipoff))}</p><p><strong>${picked?`${escape(team)} · saved ${price} at ${escape(decision.bookmaker)}`:'Pass'}</strong></p>
        ${picked?`<p class="pick-compact">1-unit paper stake · ${result}${Number.isFinite(settlement.profit_units)?` · ${units(settlement.profit_units)}`:''}</p>`:''}
        <p>${escape(decision.reason?.startsWith('Warmup or market baseline')?'Not evaluated for a bet yet — the model is still collecting or testing its initial evidence.':decision.reason??'No decision details available.')}</p>
        <details class="pick-details"><summary>Saved decision details</summary><p>Captured ${escape(timestamp(game.captured_at))}${game.model_version?` · policy ${escape(game.model_version)}`:''}. This is a saved observation; the price may no longer be available.</p>
        <dl class="pick-numbers"><div><dt>Estimated win chance</dt><dd>${Number.isFinite(decision.probability)?`${(decision.probability*100).toFixed(1)}%`:'Unavailable'}</dd></div><div><dt>Expected net return per unit</dt><dd>${units(decision.expected_return)}</dd></div><div><dt>Minimum decimal price required</dt><dd>${number(decision.required_decimal_odds,2)}</dd></div></dl></details></article>`;
    };
    const passes=next.games.filter(game=>game.decision?.action==='pass');
    root.innerHTML=candidates.map(card).join('')+(passes.length?`<details class="betting-passes"><summary>Games without a selection (${passes.length})</summary>${passes.map(card).join('')}</details>`:'');
  }
  async function refresh(date) {
    const id=++request;
    const sameDate=data&&(date?data.date===date:data.date===data.today);
    if(!sameDate) {data=null;root.innerHTML='';summary.innerHTML='';learning.innerHTML='';details.innerHTML='';}
    status.textContent='Loading paper policy…';root.setAttribute('aria-busy','true');
    try {
      if(date&&!validDate(date)) throw new Error('Invalid date.');
      const next=await json(`/api/betting${date?`?date=${encodeURIComponent(date)}`:''}`);
      if(id!==request) return;
      const server=Date.parse(next.server_time),today=Number.isFinite(server)?new Intl.DateTimeFormat('en-CA',{timeZone:'America/New_York',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date(server)):null;
      if(!validDate(next.date)||!validDate(next.today)||!validDate(next.start_date)||next.today!==today||next.date>today||(date?next.date!==date:next.date!==today)||!Array.isArray(next.games)||!['collecting','evaluating','active'].includes(next.learning?.phase)||!next.summary) throw new Error('Invalid paper policy data.');
      render(next);data=next;return next;
    } catch {
      if(id!==request) return;
      status.textContent=sameDate?'Could not refresh paper results. Showing the last loaded saved records.':'Paper policy data are unavailable for this date. Select Refresh to try again.';
    } finally {if(id===request) root.removeAttribute('aria-busy');}
  }
  return {refresh};
}
