export const PANELS=['today','picks','players','compare','archive','vegas','upsets','guide'];
export function readRoute(hash) {
  const [name,query='']=String(hash).replace(/^#/,'').split('?');
  const panel=PANELS.includes(name)?name:'today',params=new URLSearchParams(query),state={panel};
  for(const key of ['game','team']) if(/^[a-zA-Z0-9_-]{1,40}$/.test(params.get(key)??'')) state[key]=params.get(key);
  const date=params.get('date');
  if(/^\d{4}-\d{2}-\d{2}$/.test(date??'')&&Number.isFinite(Date.parse(date))&&new Date(date).toISOString().slice(0,10)===date) state.date=date;
  return state;
}
export function gameLink(game) {
  return '#archive?'+new URLSearchParams({date:game.date??game.game_date,game:game.game_id});
}
