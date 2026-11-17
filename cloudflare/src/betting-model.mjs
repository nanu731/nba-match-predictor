import {impliedProbability} from './vegas.mjs';

// These are locked paper-policy defaults, not empirically established profitable thresholds.
export const BETTING_POLICY_VERSION='betting-v1';
const MIN_TRAINING=200,MIN_CLASS=40,MIN_SUPPORT=30,RIDGE=10,MIN_RETURN=.03;
const probability=p=>Number.isFinite(p)&&p>0&&p<1;
const logit=p=>Math.log(p/(1-p));
const sigmoid=x=>x>=0?1/(1+Math.exp(-x)):Math.exp(x)/(1+Math.exp(x));
const band=p=>Math.min(4,Math.floor(p*5));
const stamp=value=>typeof value==='string'?Date.parse(value):NaN;
const outcome=value=>value===0||value===1;
const loss=(p,y)=>-Math.log(y?p:1-p);

export function pairedQuotes(snapshot) {
  const captured=stamp(snapshot.captured_at),books=new Set(),quotes=[];
  for(const quote of Array.isArray(snapshot.quotes)?snapshot.quotes:[]) {
    if(!quote) continue;
    const retrieved=stamp(quote.retrieved_at),updated=quote.updated_at==null?null:stamp(quote.updated_at);
    if(typeof quote.bookmaker!=='string'||!quote.bookmaker||books.has(quote.bookmaker)||
      !Number.isFinite(retrieved)||retrieved>captured||captured-retrieved>600000||
      (updated!==null&&(!Number.isFinite(updated)||updated>captured||captured-updated>600000))) continue;
    try {
      const home=impliedProbability(quote.home_odds),away=impliedProbability(quote.away_odds);
      quotes.push({...quote,home_decimal:1/home,away_decimal:1/away,market_probability:home/(home+away)});
      books.add(quote.bookmaker);
    } catch { /* A malformed pair cannot supply a probability or paper payout. */ }
  }
  return quotes.sort((a,b)=>a.bookmaker<b.bookmaker?-1:a.bookmaker>b.bookmaker?1:0);
}

export function usableSnapshot(snapshot) {
  if(!snapshot||typeof snapshot.game_id!=='string'||!snapshot.game_id||
    !probability(snapshot.darko_probability)||!probability(snapshot.market_probability)||
    !Number.isFinite(stamp(snapshot.captured_at))||stamp(snapshot.captured_at)>=stamp(snapshot.tipoff)||
    !Number.isFinite(stamp(snapshot.tipoff))||snapshot.has_minute_assumptions===true) return false;
  const quotes=pairedQuotes(snapshot);
  return quotes.length>=2&&Math.abs(quotes.reduce((sum,q)=>sum+q.market_probability,0)/quotes.length-snapshot.market_probability)<1e-9;
}

export function policyProbability(snapshot,policy) {
  const q=snapshot?.market_probability,r=snapshot?.darko_probability,a=policy?.coefficients?.a,b=policy?.coefficients?.b;
  if(!probability(q)||!probability(r)||!Number.isFinite(a)||!Number.isFinite(b)||b<0||b>1) return null;
  const p=sigmoid(logit(q)+a+b*(logit(r)-logit(q)));
  return probability(p)?p:null;
}

export function fitPolicy(records,cutoff) {
  const boundary=stamp(cutoff),date=new Date(boundary),year=date.getUTCFullYear()-(date.getUTCMonth()<6?1:0);
  const start=`${year}-07-01`,seen=new Set();
  const rows=(Array.isArray(records)?records:[]).filter(Boolean).sort((a,b)=>stamp(a.captured_at)-stamp(b.captured_at)).filter(row=>{
    if(!Number.isFinite(boundary)||!usableSnapshot(row)||seen.has(row.game_id)||!outcome(row.home_won)||
      !/^\d{4}-\d{2}-\d{2}$/.test(row.game_date??'')||row.game_date<start||row.game_date>=`${year+1}-07-01`||
      stamp(row.captured_at)>=boundary||!Number.isFinite(stamp(row.settled_at))||
      stamp(row.settled_at)>=boundary||stamp(row.settled_at)<=stamp(row.tipoff)) return false;
    seen.add(row.game_id);return true;
  });
  const support_bins=Array.from({length:5},(_,i)=>({lower:i/5,upper:(i+1)/5,count:0}));
  for(const row of rows) support_bins[band(row.market_probability)].count++;
  const result={status:'warmup',reason:'Collecting 200 earlier games, including 40 home wins and 40 home losses.',
    coefficients:{a:0,b:0},training_count:rows.length,training_cutoff:cutoff,policy_version:BETTING_POLICY_VERSION,support_bins};
  const wins=rows.reduce((sum,row)=>sum+row.home_won,0);
  if(rows.length<MIN_TRAINING||wins<MIN_CLASS||rows.length-wins<MIN_CLASS) return result;
  const training=rows.map(row=>({offset:logit(row.market_probability),x:logit(row.darko_probability)-logit(row.market_probability),y:row.home_won}));
  const objective=(a,b)=>training.reduce((sum,row)=>{
    const z=row.offset+a+b*row.x;
    return sum+Math.max(z,0)+Math.log1p(Math.exp(-Math.abs(z)))-row.y*z;
  },RIDGE*(a*a+b*b)/2);
  let a=0,b=0,converged=false;
  // Two-parameter Newton steps avoid thousands of gradient passes within the worker CPU budget.
  for(let iteration=0;iteration<50;iteration++) {
    let ga=RIDGE*a,gb=RIDGE*b,haa=RIDGE,hab=0,hbb=RIDGE;
    for(const row of training) {
      const p=sigmoid(row.offset+a+b*row.x),error=p-row.y,variance=p*(1-p);
      ga+=error;gb+=error*row.x;haa+=variance;hab+=variance*row.x;hbb+=variance*row.x*row.x;
    }
    const constrainedGradient=b===0?Math.min(0,gb):b===1?Math.max(0,gb):gb;
    if(Math.max(Math.abs(ga),Math.abs(constrainedGradient))<1e-7) {converged=true;break;}
    const determinant=haa*hbb-hab*hab;
    let da=(-hbb*ga+hab*gb)/determinant,db=(hab*ga-haa*gb)/determinant;
    const bounded=Math.max(0,Math.min(1,b+db))-b;
    if(bounded!==db) {db=bounded;da=-(ga+hab*db)/haa;}
    const before=objective(a,b),direction=ga*da+gb*db;
    let accepted=false;
    for(let step=1;step>=2**-24;step/=2) {
      const nextA=a+step*da,nextB=Math.max(0,Math.min(1,b+step*db));
      if(objective(nextA,nextB)<=before+1e-4*step*direction+1e-12) {
        a=nextA;b=nextB;accepted=true;break;
      }
    }
    if(!accepted) break;
  }
  if(!converged||!Number.isFinite(a)||!Number.isFinite(b)) return {...result,reason:'Calibration fit did not converge; retaining the prior policy.'};
  return {...result,status:'ready',reason:'Earlier-game fit available for prospective paper evaluation.',coefficients:{a,b}};
}

export function selectMoneyline(snapshot,policy) {
  const home_probability=policyProbability(snapshot,policy);
  const pass=reason=>({action:'pass',reason,probability:null,home_probability,side:null,bookmaker:null,
    odds:null,decimal_odds:null,expected_return:null,required_decimal_odds:null,stake:0});
  if(!usableSnapshot(snapshot)) return pass('Missing, stale, mismatched or unsupported forecast/paired prices.');
  if(policy?.status!=='ready'||home_probability===null) return pass('Warmup or market baseline: no trained paper selection.');
  if(!Number.isFinite(stamp(policy.training_cutoff))||stamp(policy.training_cutoff)>stamp(snapshot.captured_at))
    return pass('Policy training cutoff is missing or later than the decision.');
  if((policy.support_bins?.[band(snapshot.market_probability)]?.count??0)<MIN_SUPPORT)
    return pass('Fewer than 30 earlier games in this market-probability band; support is insufficient.');
  let best=null;
  for(const quote of pairedQuotes(snapshot)) for(const side of ['home','away']) {
    const p=side==='home'?home_probability:1-home_probability,decimal=quote[`${side}_decimal`];
    if(decimal<1.2||decimal>5) continue;
    const expected_return=p*decimal-1;
    if(expected_return<MIN_RETURN||best&&expected_return<=best.expected_return) continue;
    best={action:'paper_candidate',reason:'Experimental paper selection clears the locked 3% estimated-return rule.',
      probability:p,home_probability,side,bookmaker:quote.bookmaker,odds:quote[`${side}_odds`],decimal_odds:decimal,
      expected_return,required_decimal_odds:(1+MIN_RETURN)/p,stake:1};
  }
  return best??pass('No supported offered price clears the locked 3% estimated-return rule.');
}

function decisionProfit(decision,won) {
  if(decision?.action==='pass'&&decision.stake===0) return {profit:0,selected:0};
  if(decision?.action!=='paper_candidate'||decision.stake!==1||!['home','away'].includes(decision.side)||
    !Number.isFinite(decision.decimal_odds)||decision.decimal_odds<1.2||decision.decimal_odds>5) return null;
  if(decision.odds!==undefined) {
    try {if(Math.abs(1/impliedProbability(decision.odds)-decision.decimal_odds)>1e-9) return null;} catch {return null;}
  }
  return {profit:(decision.side==='home'?won:1-won)?decision.decimal_odds-1:-1,selected:1};
}

export function evaluateTrial(trial,rows,now) {
  const start=stamp(trial?.start_at),end=stamp(trial?.end_at),review=stamp(trial?.review_at),current=stamp(now);
  const empty=()=>({games:0,log_loss:null,brier:null,selections:0,profit:0,yield:null});
  const result={status:'hold',reason:'Invalid trial boundaries.',counts:{games:0,unsettled:0,voided:0},champion_metrics:empty(),challenger_metrics:empty(),market_metrics:empty()};
  const invalid=reason=>({...result,reason,counts:{...result.counts,games:0},
    champion_metrics:empty(),challenger_metrics:empty(),market_metrics:empty()});
  if(!Number.isFinite(start)||!Number.isFinite(end)||!Number.isFinite(review)||!Number.isFinite(current)||
    end-start!==28*86400000||review-end!==2*86400000) return result;
  if(current<review) return {...result,status:'pending',reason:'The locked trial and 48-hour settlement grace have not ended.'};
  const seen=new Set();
  for(const row of rows) {
    const captured=stamp(row.captured_at),settled=stamp(row.settled_at);
    if(!Number.isFinite(captured)||captured<start||captured>=end) continue;
    if(!Number.isFinite(settled)||settled>review) {result.counts.unsettled++;continue;}
    if(settled<=captured||row.game_id&&seen.has(row.game_id))
      return invalid('Invalid or duplicate prospective trial record; promotion withheld.');
    if(row.game_id) seen.add(row.game_id);
    if(row.voided===true&&row.home_won===null) {result.counts.voided++;continue;}
    if(row.voided===true||!outcome(row.home_won)||!probability(row.champion_probability)||
      !probability(row.challenger_probability)||!probability(row.market_probability))
      return invalid('Invalid prospective outcome or probability; promotion withheld.');
    const champion=decisionProfit(row.champion_decision,row.home_won),challenger=decisionProfit(row.challenger_decision,row.home_won);
    if(!champion||!challenger) return invalid('Invalid paper stake or payout; promotion withheld.');
    result.counts.games++;
    for(const [name,p,decision] of [['champion',row.champion_probability,champion],['challenger',row.challenger_probability,challenger],['market',row.market_probability,{profit:0,selected:0}]]) {
      const metrics=result[`${name}_metrics`];
      metrics.games++;metrics.log_loss=(metrics.log_loss??0)+loss(p,row.home_won);
      metrics.brier=(metrics.brier??0)+(p-row.home_won)**2;metrics.profit+=decision.profit;metrics.selections+=decision.selected;
    }
  }
  for(const metrics of [result.champion_metrics,result.challenger_metrics,result.market_metrics]) {
    if(metrics.games) {metrics.log_loss/=metrics.games;metrics.brier/=metrics.games;}
    if(metrics.selections) metrics.yield=metrics.profit/metrics.selections;
  }
  const champion=result.champion_metrics,challenger=result.challenger_metrics,market=result.market_metrics;
  if(result.counts.unsettled) return {...result,reason:'Some trial games were unresolved at the fixed endpoint; retaining champion.'};
  if(challenger.games<100||challenger.selections<20) return {...result,reason:'Fewer than 100 comparable games or 20 challenger selections; retaining champion.'};
  if(challenger.log_loss>=champion.log_loss||challenger.log_loss>market.log_loss)
    return {...result,reason:'Challenger did not pass the all-game log-loss guardrails; retaining champion.'};
  if(challenger.profit<=0||challenger.profit<=champion.profit)
    return {...result,reason:'Challenger paper profit did not improve on zero and champion; retaining champion.'};
  return {...result,status:'promote',reason:'Challenger passed the locked paper-policy gates; future profitability remains unproven.'};
}
