export const PANELS=['today','picks','players','compare','archive','vegas','upsets','guide'];
export function readRoute(hash) {
  const [name,query='']=String(hash).replace(/^#/,'').split('?');
  const panel=PANELS.includes(name)?name:'today',params=new URLSearchParams(query),state={panel};
  for(const key of ['game','team']) if(/^[a-zA-Z0-9_-]{1,40}$/.test(params.get(key)??'')) state[key]=params.get(key);
  const date=params.get('date');
  if(/^\d{4}-\d{2}-\d{2}$/.test(date??'')&&Number.isFinite(Date.parse(date))&&new Date(date).toISOString().slice(0,10)===date) state.date=date;
  if(['darko','team'].includes(params.get('model'))) state.model=params.get('model');
  if(/^(season|\d{4}-(0[1-9]|1[0-2]))$/.test(params.get('month')??'')) state.month=params.get('month');
  if(params.get('q')&&params.get('q').length<=100&&!/[\r\n]/.test(params.get('q'))) state.q=params.get('q');
  return state;
}
export function gameLink(game) {
  return '#archive?'+new URLSearchParams({date:game.date??game.game_date,game:game.game_id});
}

export function replaceView(panel,values) {
  const query=new URLSearchParams(Object.entries(values).filter(([,value])=>value&&value!=='all'));
  history.replaceState(null,'','#'+panel+(query.size?'?'+query:''));
  dispatchEvent(new Event('viewstatechange'));
}
