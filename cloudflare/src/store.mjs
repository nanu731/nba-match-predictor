// D1 owns runtime data; a failed refresh never replaces the last valid snapshot.
export const iso = () => new Date().toISOString();
export async function readCache(db, key) {
  const row = await db.prepare('SELECT * FROM cache WHERE key=?').bind(key).first();
  if (!row) return null;
  try { return {...row, data: row.payload === null ? null : JSON.parse(row.payload)}; }
  catch { return {...row, data: null, error: 'Stored data could not be read.'}; }
}
export async function writeCache(db, key, data, stamp = iso()) {
  await db.prepare(`INSERT INTO cache(key,payload,retrieved_at,attempted_at,error) VALUES(?,?,?,?,NULL)
    ON CONFLICT(key) DO UPDATE SET payload=excluded.payload,retrieved_at=excluded.retrieved_at,
    attempted_at=excluded.attempted_at,error=NULL`).bind(key,JSON.stringify(data),stamp,stamp).run();
}
export async function failCache(db,key,error,stamp=iso()) {
  await db.prepare(`INSERT INTO cache(key,attempted_at,error) VALUES(?,?,?)
    ON CONFLICT(key) DO UPDATE SET attempted_at=excluded.attempted_at,error=excluded.error`)
    .bind(key,stamp,String(error.message ?? error).slice(0,500)).run();
}
export function isFresh(row, seconds, now = Date.now()) {
  const stamp = Date.parse(row?.retrieved_at);
  return row?.data !== null && row?.data !== undefined && !row.error && Number.isFinite(stamp) && stamp <= now && now-stamp <= seconds*1000;
}
export async function refreshCache(db,key,seconds,load,{now=Date.now()}={}) {
  const previous = await readCache(db,key);
  // Rate-limit attempts too, including failures, especially Sleeper's full catalogue.
  const attempted = Date.parse(previous?.attempted_at);
  if (Number.isFinite(attempted) && attempted <= now && now-attempted < seconds*1000) return previous;
  const lease = await db.prepare(`INSERT INTO refresh_locks(key,expires_at) VALUES(?,?)
    ON CONFLICT(key) DO UPDATE SET expires_at=excluded.expires_at WHERE refresh_locks.expires_at<?`)
    .bind(key,now+120000,now).run();
  if (!lease.meta.changes) return previous;
  try {
    const data = await load(previous?.data);
    await writeCache(db,key,data,new Date(now).toISOString());
  } catch(error) { await failCache(db,key,error,new Date(now).toISOString()); }
  finally { await db.prepare('DELETE FROM refresh_locks WHERE key=?').bind(key).run(); }
  return readCache(db,key);
}
async function bulk(db,table,rows,width,suffix='') {
  const count=Math.floor(90/width);
  for(let offset=0;offset<rows.length;offset+=count) {
    const batch=rows.slice(offset,offset+count);
    await db.prepare(`INSERT INTO ${table} VALUES ${batch.map(()=>`(${Array(width).fill('?').join(',')})`).join(',')} ${suffix}`)
      .bind(...batch.flat()).run();
  }
}
export async function saveResults(db,games) {
  await bulk(db,'results',games.map(game=>[game.game_id,game.game_date,game.season,JSON.stringify(game)]),4,
    'ON CONFLICT(game_id) DO UPDATE SET game_date=excluded.game_date,season=excluded.season,payload=excluded.payload');
}
export async function allResults(db) {
  const rows=await db.prepare('SELECT payload FROM results ORDER BY game_date,game_id').all();
  return rows.results.map(row=>JSON.parse(row.payload));
}

export async function recordForecasts(db,bundle,games,infer,source,now=Date.now()) {
  const darko=source.forecast_family==='darko';
  const deployment=`${darko?'cloudflare-darko-v1':'cloudflare-v1'}:${bundle.identities['data/model.rds']}:${bundle.identities['data/score_model.rds']}`;
  const stamp=new Date(now).toISOString();
  await db.prepare('INSERT OR IGNORE INTO deployments VALUES(?,?,?)').bind(deployment,stamp,JSON.stringify(bundle.identities)).run();
  const existing=await db.prepare('SELECT game_id,home_id,away_id FROM observed_games WHERE model_id=?').bind(deployment).all();
  const identities=new Map(existing.results.map(row=>[row.game_id,row]));
  const eligible=games.filter(game=> {
    const old=identities.get(game.game_id);
    return game.status==='STATUS_SCHEDULED'&&game.completed===false&&game.season_type===2&&game.cup_final===false&&Date.parse(game.tipoff_utc)>now&&
      (!old||(old.home_id===game.home_id&&old.away_id===game.away_id));
  });
  // Enroll the complete observed slate before inference, including withheld games.
  await bulk(db,'observed_games',eligible.map(game=>[deployment,game.game_id,stamp,game.tipoff_utc,game.home_id,game.away_id,stamp,game.status,null]),9,
    'ON CONFLICT(model_id,game_id) DO UPDATE SET last_seen_at=excluded.last_seen_at,status=excluded.status');
  const observations=[],forecasts=[];
  for(const game of eligible) {
    const result=infer(game),tip=Date.parse(game.tipoff_utc),horizon=tip-now>7200000?'early':'final120';
    for(const target of ['win','score']) {
      const value=target==='win'?result:result.score;
      const identity=darko?result.model_id??'darko_rotation_preview_v1':
        target==='win'?bundle.win.model_id:bundle.score.model_id;
      const provenance=JSON.stringify({...source,...(darko?result.input_source:{}),model_id:identity,features:result.features,drivers:result.drivers,inputs:value?.inputs});
      observations.push([deployment,game.game_id,target,horizon,stamp,value?.available?'eligible':value?.reason??'unavailable',provenance]);
      if(value?.available&&Date.now()<tip) forecasts.push([deployment,game.game_id,target,horizon,stamp,game.tipoff_utc,game.home_id,game.away_id,
        JSON.stringify(target==='win'?{probability:result.probability}:value),provenance]);
    }
  }
  await bulk(db,'forecast_observations',observations,7,
    'ON CONFLICT(model_id,game_id,target,horizon) DO UPDATE SET observed_at=excluded.observed_at,reason=excluded.reason,source=excluded.source');
  for(let offset=0;offset<forecasts.length;offset+=9) {
    const batch=forecasts.slice(offset,offset+9);
    // First eligible target/horizon stays immutable. Recheck tipoff at actual SQL write time.
    await db.prepare(`INSERT OR IGNORE INTO forecasts SELECT * FROM (VALUES ${batch.map(()=>`(${Array(10).fill('?').join(',')})`).join(',')})
      WHERE julianday(column6)>julianday('now')`).bind(...batch.flat()).run();
  }
  await db.prepare(`UPDATE forecast_observations SET reason=CASE WHEN EXISTS(
    SELECT 1 FROM forecasts f WHERE f.model_id=forecast_observations.model_id AND f.game_id=forecast_observations.game_id
      AND f.target=forecast_observations.target AND f.horizon=forecast_observations.horizon)
    THEN 'issued' ELSE 'tipoff_passed_before_save' END WHERE model_id=? AND observed_at=? AND reason='eligible'`)
    .bind(deployment,stamp).run();
  const resolved=games.filter(game=>{const old=identities.get(game.game_id);return old&&old.home_id===game.home_id&&old.away_id===game.away_id&&(game.completed||['STATUS_CANCELED','STATUS_POSTPONED'].includes(game.status));});
  for(const game of resolved) await db.prepare('UPDATE observed_games SET status=?,result=? WHERE model_id=? AND game_id=? AND home_id=? AND away_id=?')
    .bind(game.status,JSON.stringify(game),deployment,game.game_id,game.home_id,game.away_id).run();
}
