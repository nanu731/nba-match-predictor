import evaluation from '../../data/spread_cover_evaluation.json' with {type:'json'};
import {fairProbability,impliedProbability} from './vegas.mjs';

// Invert the standard normal CDF on the supported American-odds range.
function normalQuantile(probability) {
  let z=0;
  for(let step=0;step<12;step++) {
    const density=Math.exp(-z*z/2)/Math.sqrt(2*Math.PI);
    let term=z,integral=z;
    for(let n=1;n<=36;n++) {term*=z*z/(2*n+1);integral+=term;}
    const correction=(0.5+density*integral-probability)/density;
    z-=correction;
    if(Math.abs(correction)<1e-13) break;
  }
  return z;
}

export function coverSpread(modelMargin,line,validUntil,challenger=false) {
  if(!Number.isFinite(modelMargin)||line?.bookmaker!=='DraftKings'||!Number.isFinite(line.home_spread)||
    Math.abs(line.home_spread)>60||!Number.isInteger(2*line.home_spread)) return null;
  let fairWin;
  try {fairWin=fairProbability(line.spread_moneylines?.home,line.spread_moneylines?.away);} catch {return null;}
  const {team,moneyline}=evaluation.coefficients;
  const mlMargin=13.898734942708304*normalQuantile(fairWin);
  const margin=challenger ? 0.25*modelMargin+.75*mlMargin:(team*modelMargin+moneyline*mlMargin)/(team+moneyline);
  const gap=margin+line.home_spread;
  const side=Math.abs(gap)<1e-9?null:gap>0?'home':'away';
  const probability=challenger?null:side?1/(1+Math.exp(-(team+moneyline)*Math.abs(gap))):0.5;
  const price=side?line.spread_prices?.[side]:null;
  let breakEven=null;
  if(price!=null) {try {breakEven=impliedProbability(price);} catch { /* Unpriced side still has a forecast. */ }}
  return {model_home_handicap:-margin,book_home_handicap:line.home_spread,side,gap:Math.abs(gap),
    probability,price:breakEven!==null?price:null,break_even:breakEven,valid_until:validUntil};
}
