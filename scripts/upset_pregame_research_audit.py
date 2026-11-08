# Independent standard-library audit; reads study inputs without changing frozen artifacts.
import csv,json,math,datetime,statistics,collections
from pathlib import Path
root=Path(__file__).resolve().parents[1]/'data/cache/upset_pregame'
def read(n):return list(csv.DictReader((root/n).open()))
def num(x):return float(x) if x not in ('','NA',None) else math.nan
def avg(xs):return statistics.mean(xs) if xs else math.nan
G=read('schedule.csv');D=read('analysis_games.csv');A={r['game_id']:r for r in read('availability_features.csv')};B={(r['game_id'],r['team_id']):r for r in read('team_boxes.csv')}
history=collections.defaultdict(list);recovery=collections.defaultdict(list)
for g in G:
 for side in ('home','away'):history[g['season'],g[side+'_id']].append(g)
for g in G+read('excluded_cup_finals.csv'):
 for side in ('home','away'):recovery[g['season'],g[side+'_id']].append(g)
for group in (history,recovery):
 for v in group.values():v.sort(key=lambda g:(g['game_date'],g['game_id']))
checks=collections.Counter();fail=[]
def check(row,col,val,kind):
 actual=row[col];checks[kind]+=1
 if isinstance(val,str):ok=actual==val
 elif isinstance(val,bool):ok=actual.upper()==str(val).upper()
 else:
  a=num(actual);ok=(math.isnan(a) and math.isnan(val)) or math.isclose(a,val,rel_tol=1e-10,abs_tol=1e-10)
 if not ok:fail.append(dict(game_id=row['game_id'],column=col,actual=actual,expected=val))
def margin(g,t):return (int(g['home_score'])-int(g['away_score']))*(1 if g['home_id']==t else -1)
def prior(g,t,group=history):return [x for x in group[g['season'],t] if x['game_date']<g['game_date']]
def out(g,t):return num(A[g['game_id']]['home_medical_out' if g['home_id']==t else 'away_medical_out'])
def profile(g,t):
 p=prior(g,t);r=p[-10:];e=p[:-10];ret={'prior_n':len(p),'prior_date':p[-1]['game_date'] if p else 'NA','margin10':avg([margin(x,t) for x in r]) if len(r)>=5 else math.nan,'form_change':avg([margin(x,t) for x in r])-avg([margin(x,t) for x in e]) if len(r)>=5 and len(e)>=5 else math.nan}
 rp=prior(g,t,recovery);ret['rest']=min(7,(datetime.date.fromisoformat(g['game_date'])-datetime.date.fromisoformat(rp[-1]['game_date'])).days) if rp else math.nan
 return ret
samples=set(round(i*(len(D)-1)/29) for i in range(30));edge=[]
for idx,g in enumerate(D):
 dog=g['dog_id'];fav=g['favorite_id'];ps={t:profile(g,t) for t in [dog,fav]}
 for t,prefix in [(dog,'dog_'),(fav,'fav_')]:
  for col,val in ps[t].items():check(g,prefix+col,val,'chronological')
 for col,src in [('margin_diff','margin10'),('form_change','form_change'),('rest_diff','rest')]:check(g,col,ps[dog][src]-ps[fav][src],'chronological')
 meetings=[x for x in prior(g,dog) if fav in [x['home_id'],x['away_id']]]
 check(g,'last_meeting',margin(meetings[-1],dog) if meetings else math.nan,'head_to_head')
 m=margin(g,dog);period=int(g['period']);win=m>0;close=m<0 and (m>=-5 or period>4)
 check(g,'margin',m,'outcome');check(g,'outcome','win' if win else 'close_loss' if close else 'other_loss','outcome')
 for col,val in [('win',int(win)),('close_loss',int(close)),('close_margin_loss',m<0 and m>=-5),('overtime_loss',m<0 and period>4)]:check(g,col,val,'outcome')
 if m==-5 or (m< -5 and period>4):edge.append(dict(game_id=g['game_id'],margin=m,period=period,outcome=g['outcome']))
 for t,col in [(dog,'dog_b2b'),(fav,'favorite_b2b')]:check(g,col,ps[t]['rest']==1 if not math.isnan(ps[t]['rest']) else math.nan,'rest_flags')
 av=A[g['game_id']];dev={}
 for t,side in [(g['home_id'],'home'),(g['away_id'],'away')]:
  five=prior(g,t)[-5:];mean=avg([out(x,t) for x in five]) if len(five)==5 else math.nan;dev[t]=out(g,t)-mean
  check(av,side+'_out_prior_mean5',mean,'availability_prior5');check(av,side+'_out_deviation5',dev[t],'availability_prior5')
 check(g,'medical_out_advantage',out(g,fav)-out(g,dog),'availability_orientation');check(g,'absence_shock_advantage',dev[fav]-dev[dog],'availability_orientation')
 if idx not in samples:continue
 for t,prefix in [(dog,'dog_'),(fav,'fav_')]:
  recent=prior(g,t)[-10:];stats=[]
  for x in recent:
   opp=x['away_id'] if x['home_id']==t else x['home_id'];a=B.get((x['game_id'],t),{});b=B.get((x['game_id'],opp),{})
   v={k:num(a.get(k)) for k in ['fg3a','fga','fta','oreb','dreb','turnovers']};v.update({'opp_'+k:num(b.get(k)) for k in ['fg3a','fga','fta','oreb','dreb','turnovers']})
   v['poss']=((v['fga']+.44*v['fta']-v['oreb']+v['turnovers'])+(v['opp_fga']+.44*v['opp_fta']-v['opp_oreb']+v['opp_turnovers']))/2
   v['orb_chances']=v['oreb']+v['opp_dreb'];v['opp_orb_chances']=v['opp_oreb']+v['dreb'];v['minutes']=48+5*(int(x['period'])-4);stats.append(v)
  for col,n,d in [('three_share','fg3a','fga'),('allow_three','opp_fg3a','opp_fga'),('orb_rate','oreb','orb_chances'),('allow_orb','opp_oreb','opp_orb_chances'),('tov_rate','turnovers','poss'),('force_tov','opp_turnovers','poss'),('pace','poss','minutes')]:
   nsum=sum(v[n] for v in stats);dsum=sum(v[d] for v in stats);value=nsum/dsum*(48 if col=='pace' else 1) if len(stats)>=5 and dsum>0 else math.nan
   check(g,prefix+col,value,'box_rate_sample')
report=dict(rows=len(D),sampled_box_rows=len(samples),comparisons=dict(checks),failures=fail,edge_case_count=len(edge),edge_cases=edge[:8],overtime_losses_over5=sum(x['margin']< -5 for x in edge))
(root/'feature_audit.json').write_text(json.dumps(report,indent=2));print(json.dumps(report,indent=2));assert not fail
