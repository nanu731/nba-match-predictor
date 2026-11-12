import {nyDate,timestamp,validDate} from './feeds.mjs';
import {readCache,isFresh} from './store.mjs';
import {validDarkoSnapshot,darkoTeamRatings} from './lineup.mjs';

const audience='https://nbapredictions.happybuddha1008.workers.dev/api/automation/darko';
let signingKeys,keysAt=0,keyAttemptAt=-Infinity;
const decode=value=>Uint8Array.from(atob(value.replaceAll('-','+').replaceAll('_','/')),char=>char.charCodeAt(0));
const jsonPart=value=>JSON.parse(new TextDecoder().decode(decode(value)));

export async function verifyRefreshIdentity(request,now=Date.now(),fetcher=fetch) {
  const token=request.headers.get('Authorization')?.match(/^Bearer ([A-Za-z0-9_.-]{1,10000})$/)?.[1];
  if(!token) return false;
  try {
    const parts=token.split('.');
    if(parts.length!==3) return false;
    const header=jsonPart(parts[0]),claims=jsonPart(parts[1]),seconds=now/1000;
    if(header.alg!=='RS256'||typeof header.kid!=='string'||
      typeof claims.jti!=='string'||claims.jti.length<1||claims.jti.length>200||
      claims.iss!=='https://token.actions.githubusercontent.com'||claims.aud!==audience||
      claims.repository!=='nanu731/nba-match-predictor'||claims.repository_id!=='1445846373'||claims.repository_owner_id!=='173501164'||
      claims.ref!=='refs/heads/main'||claims.workflow_ref!=='nanu731/nba-match-predictor/.github/workflows/darko-refresh.yml@refs/heads/main'||
      !['schedule','workflow_dispatch'].includes(claims.event_name)||
      ![claims.iat,claims.nbf,claims.exp].every(Number.isFinite)||claims.iat>seconds+30||claims.nbf>seconds+30||
      claims.exp<=seconds||claims.exp-claims.iat>600||claims.iat<seconds-600) return false;
    if(!signingKeys||now-keysAt>3600000||(!signingKeys.some(key=>key.kid===header.kid)&&now-keysAt>=60000)) {
      if(now-keyAttemptAt<60000) return false;
      keyAttemptAt=now;
      const response=await fetcher('https://token.actions.githubusercontent.com/.well-known/jwks',{signal:AbortSignal.timeout(5000)});
      if(!response.ok) return false;
      const text=await response.text();
      if(text.length>65536) return false;
      const value=JSON.parse(text);
      if(!Array.isArray(value.keys)||value.keys.length>20) return false;
      signingKeys=value.keys;keysAt=now;
    }
    const jwk=signingKeys.find(key=>key.kid===header.kid&&key.kty==='RSA'&&key.use==='sig'&&key.alg==='RS256');
    if(!jwk) return false;
    const key=await crypto.subtle.importKey('jwk',jwk,{name:'RSASSA-PKCS1-v1_5',hash:'SHA-256'},false,['verify']);
    return await crypto.subtle.verify('RSASSA-PKCS1-v1_5',key,decode(parts[2]),new TextEncoder().encode(parts.slice(0,2).join('.')));
  } catch {return false;}
}

// Called only after signature/identity verification; a POST token authorizes one publication attempt.
export async function consumeRefreshToken(db,request,now=Date.now()) {
  const token=request.headers.get('Authorization').slice(7),claims=jsonPart(token.split('.')[1]);
  if(typeof claims.jti!=='string'||!claims.jti.length||claims.jti.length>200||!Number.isFinite(claims.exp)||claims.exp*1000<=now) return false;
  const digest=await crypto.subtle.digest('SHA-256',new TextEncoder().encode(`${claims.iss}:${claims.jti}`));
  const hash=Array.from(new Uint8Array(digest),value=>value.toString(16).padStart(2,'0')).join('');
  const stamp=new Date(now).toISOString();
  await db.prepare("DELETE FROM cache WHERE key>=? AND key<? AND json_extract(payload,'$.expires_at')<=CAST(strftime('%s','now') AS INTEGER)*1000")
    .bind('refresh-used:','refresh-used;').run();
  const result=await db.prepare(`INSERT OR IGNORE INTO cache(key,payload,retrieved_at,attempted_at,error)
    SELECT ?,?,?,?,NULL WHERE julianday(?)>julianday('now')`)
    .bind(`refresh-used:${hash}`,JSON.stringify({expires_at:claims.exp*1000}),stamp,stamp,new Date(claims.exp*1000).toISOString()).run();
  return result.meta.changes===1;
}

export function validRatingSnapshot(snapshot,now=Date.now()) {
  const date=snapshot?.ratings_through,acquired=Date.parse(timestamp(snapshot?.acquired_at));
  if(snapshot?.source!=='DARKO'||!validDate(date)||date>nyDate(new Date(now).toISOString())||
    now-Date.parse(`${date}T00:00:00Z`)>7*86400000||!Number.isFinite(acquired)||acquired>now||
    acquired<Date.parse(`${date}T00:00:00Z`)||!/^[a-f0-9]{64}$/.test(snapshot.sha256??'')||
    !Array.isArray(snapshot.players)||snapshot.players.length<300||snapshot.players.length>800) return false;
  const ids=new Set();
  return snapshot.players.every(player=>{
    if(typeof player.player_id!=='string'||!/^\d+$/.test(player.player_id)||ids.has(player.player_id)||
      !['name','team'].every(field=>typeof player[field]==='string'&&player[field].trim().length>0&&player[field].length<=100)||
      ![player.offense,player.defense,player.pace].every(Number.isFinite)||
      (player.mpg!==null&&!Number.isFinite(player.mpg))||
      Math.abs(player.offense)>30||Math.abs(player.defense)>30||player.mpg<0||player.mpg>48||player.pace<70||player.pace>135) return false;
    ids.add(player.player_id);return true;
  });
}

export async function publishDarkoRefresh(db,input,now=Date.now()) {
  const today=nyDate(new Date(now).toISOString()),ratings=input?.rating_snapshot;
  if(input?.missing_minutes_game_ids!==undefined&&(!Array.isArray(input.missing_minutes_game_ids)||
    input.missing_minutes_game_ids.some(id=>typeof id!=='string'||!/^\d+$/.test(id))))
    throw new Error('Invalid missing-minute game identities.');
  if(input?.date!==today||!validDarkoSnapshot(input,now)||!validRatingSnapshot(ratings,now)||
    input.ratings_as_of!==`${ratings.ratings_through}T00:00:00Z`||input.ratings_through!==ratings.ratings_through)
    throw new Error('Invalid or expired DARKO refresh.');
  const [schedule,previous,previousRatings]=await Promise.all([
    readCache(db,`schedule:${today}`),readCache(db,`darko:${today}`),readCache(db,'darko-ratings')]);
  if(previous?.data?.rotation_as_of&&Date.parse(input.rotation_as_of)<Date.parse(previous.data.rotation_as_of))
    throw new Error('Older rotations cannot replace the current slate.');
  if(!isFresh(schedule,1200,now)||!Array.isArray(schedule.data)) throw new Error('A fresh schedule is required.');
  if(previousRatings?.data&&(ratings.ratings_through<previousRatings.data.ratings_through||
    Date.parse(ratings.acquired_at)<Date.parse(previousRatings.data.acquired_at))) throw new Error('Older ratings cannot replace the saved snapshot.');
  const eligible=schedule.data.filter(game=>game.status==='STATUS_SCHEDULED'&&!game.completed&&game.season_type===2&&
    game.cup_final===false&&typeof game.neutral_site==='boolean'&&Date.parse(game.tipoff_utc)>now);
  const lookup=new Map(eligible.map(game=>[game.game_id,game]));
  const players=new Map(ratings.players.map(player=>[player.player_id,player]));
  const rows=new Map((previous?.data?.games??[]).filter(row=>{
    const game=lookup.get(row.game_id);
    return game&&game.home_id===row.home_id&&game.away_id===row.away_id;
  }).map(row=>[row.game_id,{...row,source:row.source??{
    ratings_as_of:previous.data.ratings_as_of,rotation_as_of:previous.data.rotation_as_of,
    ratings_through:previous.data.ratings_through,observed_at:previous.retrieved_at}}]));
  // Known missing workloads invalidate current service, never historical archives.
  const missingIds=input.missing_minutes_game_ids??[];
  if(new Set(missingIds).size!==missingIds.length||missingIds.some(id=>input.games.some(row=>row.game_id===id)))
    throw new Error('Conflicting missing-minute game identities.');
  for(const id of missingIds) {
    const prior=rows.get(id);
    if(prior&&Date.parse(prior.source.rotation_as_of)<=Date.parse(input.rotation_as_of)) rows.delete(id);
  }
  let prepared=0;
  for(const row of input.games) {
    const game=lookup.get(row.game_id);
    if(!game) continue;
    if(game.home_id!==row.home_id||game.away_id!==row.away_id||
      !row.home.concat(row.away).every(player=>player.minutes===0||
        (players.has(player.player_id)&&players.get(player.player_id).mpg!==null&&player.offense===players.get(player.player_id).offense&&player.defense===players.get(player.player_id).defense)))
      throw new Error('A game or player rating identity does not match.');
    const prior=rows.get(row.game_id);
    if(prior&&Date.parse(prior.source.rotation_as_of)>Date.parse(input.rotation_as_of)) continue;
    const teamName=name=>name==='LA Clippers'?'Los Angeles Clippers':name;
    const minute_assumptions=input.minute_policy==='dash-zero-v1'?ratings.players.filter(player=>
      player.mpg===null&&[teamName(game.home_team),teamName(game.away_team)].includes(teamName(player.team)))
      .map(player=>({player_id:player.player_id,name:player.name,team:player.team,assumed_minutes:0})):[];
    rows.set(row.game_id,{game_id:row.game_id,home_id:row.home_id,away_id:row.away_id,possessions:row.possessions,
      ratings:darkoTeamRatings(row),source:{minute_policy:input.minute_policy??null,minute_assumptions,ratings_as_of:input.ratings_as_of,rotation_as_of:input.rotation_as_of,
        ratings_through:input.ratings_through,ratings_acquired_at:ratings.acquired_at,
        source_sha256:ratings.sha256,observed_at:new Date(now).toISOString()}});
    prepared++;
  }
  if(eligible.length&&!prepared&&!(input.missing_minutes_game_ids??[]).some(id=>lookup.has(id))) throw new Error('No scheduled matchup was prepared; saved forecasts retained.');
  const stamp=new Date(now).toISOString();
  const snapshot={source:'DARKO',date:today,ratings_as_of:input.ratings_as_of,rotation_as_of:input.rotation_as_of,
    ratings_through:input.ratings_through,model_id:'darko_rotation_preview_v1',games:[...rows.values()]};
  // Materialize both version checks before writing either row in one atomic statement.
  const result=await db.prepare(`WITH allowed AS MATERIALIZED (
      SELECT (SELECT retrieved_at FROM cache WHERE key='darko-ratings') IS ?
        AND (SELECT retrieved_at FROM cache WHERE key=?) IS ? AS ok
    ), updates(key,payload,retrieved_at,attempted_at,error) AS (VALUES(?,?,?,?,NULL),(?,?,?,?,NULL))
    INSERT INTO cache(key,payload,retrieved_at,attempted_at,error)
    SELECT updates.* FROM updates,allowed WHERE allowed.ok
    ON CONFLICT(key) DO UPDATE SET payload=excluded.payload,retrieved_at=excluded.retrieved_at,
      attempted_at=excluded.attempted_at,error=NULL`)
    .bind(previousRatings?.retrieved_at??null,`darko:${today}`,previous?.retrieved_at??null,
      'darko-ratings',JSON.stringify(ratings),stamp,stamp,
      `darko:${today}`,JSON.stringify(snapshot),stamp,stamp).run();
  if(result.meta.changes!==2) throw new Error('A concurrent refresh completed first. Retry with current inputs.');
  return {date:today,prepared,scheduled:eligible.length,retained:rows.size-prepared,ratings_through:ratings.ratings_through};
}
