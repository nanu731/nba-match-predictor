# Independent standard-library audit; reads study inputs without changing frozen artifacts.
import csv,json,math,statistics
from pathlib import Path
root=Path(__file__).resolve().parents[1]/'data/cache/upset_pregame'
def read(n): return list(csv.DictReader((root/n).open()))
def name(s): return 'LA Clippers' if s=='Los Angeles Clippers' else s
def key(r,date): return (r[date],name(r['home_team']),name(r['away_team']))
def prob(a):
 a=float(a);return 100/(100+a) if a>0 else -a/(100-a)
cons={key(r,'date_utc'):r for r in read('consensus_closing_prices.csv')}
games=read('games_odds.csv'); paired=[]
for r in games:
 if r['odds_phase']!='close':continue
 c=cons.get(key(r,'game_date'))
 if not c or any(int(r[s])!=int(c[s]) for s in ['home_score','away_score']):continue
 hp=prob(r['home_moneyline']);ap=prob(r['away_moneyline']);p=hp/(hp+ap);q=float(c['home_no_vig_close_prob'])
 paired.append(dict(game_id=r['game_id'],date=r['game_date'],home=r['home_team'],away=r['away_team'],season=r['season'],provider=r['provider_name'],home_moneyline=r['home_moneyline'],away_moneyline=r['away_moneyline'],p=p,consensus=q,delta=abs(p-q),threshold_flip=(min(p,1-p)<=.45)!=(min(q,1-q)<=.45),favorite_flip=(p-.5)*(q-.5)<0, favorite_tie_change=(p==.5)!=(q==.5),source=r['odds_cache']))
def stats(z):
 a=sorted(r['delta'] for r in z)
 def quantile(p):
  i=(len(a)-1)*p;return a[int(i)]*(1-i%1)+a[math.ceil(i)]*(i%1)
 return dict(n=len(z),mae=statistics.mean(a),median=statistics.median(a),p95=quantile(.95),maximum=max(a),threshold_flips=sum(r['threshold_flip'] for r in z),favorite_flips=sum(r['favorite_flip'] for r in z),favorite_tie_changes=sum(r['favorite_tie_change'] for r in z))
report=dict(overall=stats(paired),seasons={s:stats([r for r in paired if r['season']==s]) for s in sorted({r['season'] for r in paired})},largest=sorted(paired,key=lambda r:r['delta'],reverse=True)[:5])
if (root/'analysis_games.csv').exists():
 independent={};outcomes={}
 for r in games:
  if r['odds_phase']=='close' or (r['odds_phase']=='open' and not r.get('consensus_home_probability')):
   hp=prob(r['home_moneyline']);ap=prob(r['away_moneyline']);hp=hp/(hp+ap)
  elif r.get('consensus_home_probability'):hp=float(r['consensus_home_probability'])
  else:continue
  doghome=hp<.5;p=min(hp,1-hp)
  ml=(r['home_moneyline'] if doghome else r['away_moneyline']) if r['odds_phase']=='close' or not r.get('consensus_home_probability') else ''
  if hp==.5 or not (p<=.45 or (ml and float(ml)>=120)):continue
  margin=(int(r['home_score'])-int(r['away_score']))*(1 if doghome else -1)
  outcome='win' if margin>0 else 'close_loss' if margin>=-5 or int(r['period'])>4 else 'other_loss'
  independent[r['game_id']]=outcome
  outcomes.setdefault(r['season'],dict(win=0,close_loss=0,other_loss=0))[outcome]+=1
 actual={r['game_id']:r['outcome'] for r in read('analysis_games.csv')}
 assert independent==actual,(len(independent),len(actual))
 report['outcome_agreement']=dict(exact=independent==actual, rows=len(actual), seasons=outcomes)
else:
 raise FileNotFoundError('Run study analysis before the complete independent audit')
(root/'source_audit.json').write_text(json.dumps(report,indent=2))
print(json.dumps(report,indent=2))
