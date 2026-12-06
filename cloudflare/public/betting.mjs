import {teamLogo} from './team-logo.mjs';
import {gameLink} from './navigation.mjs';
const validDate=value=>typeof value==='string'&&/^\d{4}-\d{2}-\d{2}$/.test(value)&&Number.isFinite(Date.parse(value))&&new Date(value).toISOString().slice(0,10)===value;
const number=(value,digits=0)=>Number.isFinite(value)?value.toFixed(digits):'Unavailable';
const units=value=>Number.isFinite(value)?`${value>0?'+':''}${value.toFixed(2)} units`:'Unavailable';
const timestamp=value=>Number.isFinite(Date.parse(value))?new Intl.DateTimeFormat('en-US',{timeZone:'America/New_York',month:'short',day:'numeric',hour:'numeric',minute:'2-digit',timeZoneName:'short'}).format(new Date(value)):'Time unavailable';

export function minimumAmerican(decimalPrice) {
  if(!Number.isFinite(decimalPrice)||decimalPrice<=1) return null;
  const price=Math.ceil((decimalPrice>=2?(decimalPrice-1)*100:-100/(decimalPrice-1))-1e-10);
  return price===-100?100:price;
}
export function returnSensitivity(probability,decimalPrice) {
  if(!Number.isFinite(probability)||probability<0||probability>1||!Number.isFinite(decimalPrice)||decimalPrice<=1) return [];
  return [0,.02,.05].map(reduction=>({reduction,probability:Math.max(0,probability-reduction),expected_return:Math.max(0,probability-reduction)*decimalPrice-1}));
}
const american=value=>Number.isFinite(value)?`${value>0?'+':''}${value}`:'Unavailable';
function evidenceMarkup(evidence,escape) {
  if(!evidence) return '';
  const path=evidence.profit_path??[],shopping=evidence.price_shopping??{},closing=evidence.closing_coverage??{};
  const values=[0,...path.map(point=>point.cumulative_profit_units)],low=Math.min(...values),high=Math.max(...values),span=high-low||1;
  const points=values.map((value,index)=>`${10+index/Math.max(1,values.length-1)*580},${110-(value-low)/span*100}`).join(' ');
  const curve=path.length?`<svg viewBox="0 0 600 130" role="img" aria-label="Cumulative simulated profit in settlement order, starting at zero" style="max-width:100%;height:auto"><line x1="10" x2="590" y1="${110-(0-low)/span*100}" y2="${110-(0-low)/span*100}" stroke="currentColor" opacity="0.25"/><polyline points="${points}" fill="none" stroke="currentColor" stroke-width="2"/></svg><p>Range ${units(low)} to ${units(high)}. Starts at 0 units · ends at ${units(values.at(-1))}. Largest drop from a previous peak: ${units(evidence.max_drawdown_units)}.</p>`:'<p>No settled simulated selections yet. A profit curve will appear after selections finish.</p>';
  const metrics=value=>value?`${number(value.games)} games · ${number(value.selections)} selections · ${units(value.profit)} · yield ${Number.isFinite(value.yield)?number(value.yield*100,1)+'%':'unavailable'} · log loss ${number(value.log_loss,3)} · Brier ${number(value.brier,3)}`:'No completed evaluation';
  return `<details class="pick-details"><summary>Profit, price shopping and test history · all dates</summary><p>${escape(evidence.scope)}</p>${curve}
    ${path.length?`<details><summary>Profit by settled selection (${path.length})</summary><div class="moneyline-table" tabindex="0"><table><caption>Settlement order; equal timestamps ordered by game ID</caption><thead><tr><th>Game</th><th>Settled</th><th>Profit</th><th>Total</th><th>Drawdown</th></tr></thead><tbody>${path.map(point=>`<tr><td><a href="${escape(gameLink({game_id:point.game_id,date:point.game_date}))}">${escape(point.away??'Away')} at ${escape(point.home??'Home')}</a></td><td>${escape(timestamp(point.settled_at))}</td><td>${units(point.profit_units)}</td><td>${units(point.cumulative_profit_units)}</td><td>${units(point.drawdown_units)}</td></tr>`).join('')}</tbody></table></div></details>`:''}
    <h4>Same picks, different saved prices</h4><p>${number(shopping.matched_games)} of ${number(shopping.settled_selections)} settled selections had a fresh DraftKings price for the same side at capture. ${number(shopping.missing_reference_games)} had no usable reference.</p>
    ${shopping.matched_games?`<p>Saved selections: ${units(shopping.selected_profit_units)}. DraftKings reference: ${units(shopping.reference_profit_units)}. Difference on these matched games: ${units(shopping.difference_units)}.</p>`:''}
    <p class="feed-status">This compares observed prices on identical selections. It does not confirm that either price could have been placed.</p>
    <h4>Closing-price coverage</h4><p>${number(closing.matched_games)} of ${number(closing.selected_games)} saved selections have a matching DraftKings closing reference. Missing: ${number(closing.missing_games)}. Each available comparison appears with its saved decision.</p>
    <h4>Every saved candidate test</h4>${evidence.trials?.length?evidence.trials.map(trial=>`<article class="betting-game"><h4>${escape(trial.status==='promote'?'Promoted':trial.status==='hold'?'Retained previous policy':'Awaiting review')}</h4><p>${escape(timestamp(trial.start_at))} to ${escape(timestamp(trial.end_at))}; review ${escape(timestamp(trial.review_at))}.</p><p>${escape(trial.reason)}</p><p>Previous policy ${escape(trial.champion.id??'Unknown')} · ${number(trial.champion.training_count)} training games, trained through ${escape(timestamp(trial.champion.training_cutoff))}. Candidate ${escape(trial.challenger.id??'Unknown')} · ${number(trial.challenger.training_count)} training games, trained through ${escape(timestamp(trial.challenger.training_cutoff))}.</p>${trial.counts?`<p>${number(trial.counts.games)} comparable games · ${number(trial.counts.unsettled)} unsettled · ${number(trial.counts.voided)} void. Reviewed ${escape(timestamp(trial.reviewed_at))}.</p>`:''}<p>Previous policy: ${metrics(trial.champion_metrics)}.<br>Candidate: ${metrics(trial.challenger_metrics)}.<br>Market: ${metrics(trial.market_metrics)}.</p></article>`).join(''):'<p>No candidate tests have started yet.</p>'}</details>`;
}

export function setupBetting({json,escape}) {
  const root=document.getElementById('betting-games'),status=document.getElementById('betting-status'),learning=document.getElementById('betting-learning'),summary=document.getElementById('betting-summary'),details=document.getElementById('betting-policy-details');
  let request=0,data=null;
  function render(next) {
    const phase=next.learning,stats=next.summary;
    const labels={collecting:'Before the first simulated pick',evaluating:'Testing a candidate',active:'Active simulated picks'};
    learning.innerHTML=`<h4>${labels[phase.phase]}</h4><p>${phase.phase==='collecting'?`${number(phase.training_games)} / ${number(phase.minimum_training_games)} qualifying games collected for training. A new strategy then has to pass a 28-day test.`:
      `${number(phase.training_games)} training games · ${phase.phase==='evaluating'?'Candidate fixed for a 28-day test.':'Active policy fixed while new candidates are tested.'}`}</p>`;
    details.innerHTML=`<p>Updated ${escape(timestamp(next.server_time))}.${phase.model_version?` Policy ${escape(phase.model_version)}${phase.trained_at?` · trained ${escape(timestamp(phase.trained_at))}`:''}.`:''}${phase.trial_ends_at?` Current test ends ${escape(timestamp(phase.trial_ends_at))}.`:''}</p>${phase.reason?`<p>${escape(phase.reason)}</p>`:''}${phase.last_review?.reason?`<p>Last review: ${escape(phase.last_review.reason)}</p>`:''}`;
    if(phase.phase==='collecting') details.innerHTML+='<p>Enough data to train does not prove profitability.</p>';
    details.innerHTML+=evidenceMarkup(next.evidence,escape);
    const coverage=next.coverage;
    if(coverage) details.innerHTML+=`<h4>Collection coverage · selected date</h4><p>${coverage.known_schedule_games??'Unknown'} scheduled · ${coverage.recorded_games} recorded · ${coverage.on_time_games} captured on time · ${coverage.darko_games} with DARKO · ${coverage.paired_books_games} with two usable books · ${coverage.eligible_games} eligible · ${coverage.settled_eligible_games} eligible with finals.</p><p class="feed-status">Last successful policy check: ${escape(timestamp(coverage.collection_last_success_at))}. Last attempt: ${escape(timestamp(coverage.collection_last_attempt_at))}. These groups overlap. ${Object.entries(coverage.overlapping_failures).map(([key,value])=>`${escape(key.replaceAll('_',' '))}: ${value}`).join(' · ')}.</p>`;
    summary.innerHTML=[['Net paper profit',units(stats.profit_units)],['Settled / selected',`${number(stats.settled)} / ${number(stats.selections)}`],['Wins / losses / voids',`${number(stats.wins)} / ${number(stats.losses)} / ${number(stats.voids)}`],['Settled stakes',`${number(stats.staked_units,1)} units`],['Yield',Number.isFinite(stats.yield)?`${(stats.yield*100).toFixed(1)}%`:'Not available yet'],['Pending',number(stats.pending)]].map(([label,value])=>`<div><dt>${label}</dt><dd>${value}</dd></div>`).join('');

    const candidates=next.games.filter(game=>game.decision?.action==='paper_candidate');
    status.textContent=`${next.date} · ${next.date<next.start_date?`Paper tracking starts ${next.start_date}.`:candidates.length?`${candidates.length} saved paper selection${candidates.length===1?'':'s'}.`:'No simulated bets selected for this date.'}`;
    const missing=coverage?.overlapping_failures?.missing_record;
    if(coverage?.schedule_available&&Number.isInteger(missing)&&missing>0)
      status.textContent+=` ${missing} scheduled game${missing===1?' has':'s have'} no saved decision.`;
    const reasons={
      'Warmup or market baseline: no trained paper selection.':'The strategy was still collecting or testing games when this decision was saved.',
      'Missing, stale, mismatched or unsupported forecast/paired prices.':'A current forecast and matching sportsbook prices were unavailable.',
      'Policy training cutoff is missing or later than the decision.':'There was no verified strategy trained before this game.',
      'Fewer than 30 earlier games in this market-probability band; support is insufficient.':'Fewer than 30 earlier games had similar odds.',
      'No supported offered price clears the locked 3% estimated-return rule.':'No eligible price offered the required 3% estimated return.',
      'Experimental paper selection clears the locked 3% estimated-return rule.':'At the saved odds, the estimated return met the 3% minimum.'
    };
    const card=game=>{
      const decision=game.decision,picked=decision.action==='paper_candidate',settlement=game.settlement??{};
      const result={won:'Won',lost:'Lost',void:'Void',pending:'Pending result'}[settlement.status]??'Pending result';
      const team=['home','away'].includes(decision.side)?game[decision.side]:'Team unavailable';
      const sensitivity=returnSensitivity(decision.probability,decision.decimal_odds),close=game.closing_comparison;
      const price=Number.isFinite(decision.odds)?`${decision.odds>0?'+':''}${decision.odds}`:'Unavailable';
      return `<article class="betting-game"><h4>${teamLogo(game.away_id)}${escape(game.away)} at ${teamLogo(game.home_id)}${escape(game.home)}</h4><p><strong>${picked?`${escape(team)} · saved ${price} at ${escape(decision.bookmaker)}`:'Pass'}</strong></p>
        ${picked?`<p class="pick-compact">1-unit paper stake · ${result}${Number.isFinite(settlement.profit_units)?` · ${units(settlement.profit_units)}`:''}</p>`:''}
        <p>${escape(reasons[decision.reason]??decision.reason??'No decision details available.')}</p>
        <details class="pick-details"><summary>${picked?'See the numbers':'Decision record'}</summary><p>Tipoff ${escape(timestamp(game.tipoff))}. Captured ${escape(timestamp(game.captured_at))}${game.model_version?` · policy ${escape(game.model_version)}`:''}. This is a saved observation; the price may no longer be available.</p>
        ${picked?`<dl class="pick-numbers"><div><dt>Estimated win chance</dt><dd>${Number.isFinite(decision.probability)?`${(decision.probability*100).toFixed(1)}%`:'Unavailable'}</dd></div><div><dt>Estimate above break-even</dt><dd>${Number.isFinite(decision.probability)&&Number.isFinite(decision.decimal_odds)&&decision.decimal_odds>1?`${number((decision.probability-1/decision.decimal_odds)*100,1)} percentage points`:'Unavailable'}</dd></div><div><dt>Expected net return per unit</dt><dd>${units(decision.expected_return)}</dd></div><div><dt>Minimum price required</dt><dd>${american(minimumAmerican(decision.required_decimal_odds))} (${number(decision.required_decimal_odds,2)} decimal)</dd></div></dl>`: ''}${picked&&sensitivity.length?`<h5>If the win estimate is too high</h5><p>${sensitivity.map(row=>`${row.reduction?`${number(row.reduction*100)} percentage points lower`:'Saved estimate'}: ${units(row.expected_return)} expected per unit`).join(' · ')}.</p><p class="feed-status">The break-even cushion is the estimated win chance minus the win rate needed at the saved price; it is not confidence. These are assumptions, not confidence intervals. They keep the saved price fixed and do not change the selection.</p>`:''}
        ${picked?close?`<h5>Saved price vs ${escape(close.reference_book)} close</h5><p>${american(close.saved_odds)} saved · ${american(close.closing_odds)} closing reference. Payout difference: ${number(close.price_ratio_advantage*100,1)}%. ${close.same_book?'Same sportsbook.':'Different sportsbooks.'}</p><p>Expected return at the closing market’s margin-adjusted chance: ${units(close.closing_fair_expected_return)} per unit. Retrieved ${escape(timestamp(close.source_retrieved_at))}.</p><p class="feed-status">A better closing comparison does not prove the bet was profitable or the price was available to place.</p>`:'<p>No matching saved closing reference is available.</p>':''}</details></article>`;
    };
    const passes=next.games.filter(game=>game.decision?.action==='pass');
    root.innerHTML=candidates.map(card).join('')+(passes.length?`<details class="betting-passes"><summary>Recorded passes (${passes.length})</summary>${passes.map(card).join('')}</details>`:'');
  }
  async function refresh(date) {
    const id=++request;
    const sameDate=data&&(date?data.date===date:data.date===data.today);
    if(!sameDate) {data=null;root.innerHTML='';summary.innerHTML='';learning.innerHTML='';details.innerHTML='';}
    status.textContent='Loading simulated picks…';root.setAttribute('aria-busy','true');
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
