import {nyDate,validDate} from './feeds.mjs';
import {readCache,writeCache} from './store.mjs';
import {darkoPrediction} from './lineup.mjs';

export const ARCHIVE_START = '2026-11-06';
// Final regular-season date in the NBA's 2026–27 schedule release.
export const REGULAR_SEASON_END = '2027-04-11';
const firstMonth = ARCHIVE_START.slice(0,7);
const outsideKey = month => `archive-finals:${month.replace('-','')}`;

export async function saveOutsideModelFinals(db,month,finals,today,now) {
  const relevant = finals.filter(game => game.game_date >= ARCHIVE_START && game.game_date <= today &&
    game.game_date.slice(0,7).replace('-','') === month);
  if (!relevant.length) return;
  const key = outsideKey(month);
  const previous = await readCache(db,key);
  const merged = new Map((previous?.data ?? []).map(game => [game.game_id,game]));
  let changed = false;
  for (const game of relevant) {
    if (JSON.stringify(merged.get(game.game_id)) === JSON.stringify(game)) continue;
    merged.set(game.game_id,game);
    changed = true;
  }
  if (changed) await writeCache(db,key,[...merged.values()],new Date(now).toISOString());
}

export function archiveMonth(requested,today) {
  const latest = today.slice(0,7) < firstMonth ? firstMonth : today.slice(0,7);
  const month = requested ?? latest;
  return validDate(`${month}-01`) && month >= firstMonth && month <= latest ? month : null;
}

function compactGame(game) {
  const final = game.status === 'STATUS_FINAL' && game.completed === true &&
    Number.isInteger(game.home_score) && Number.isInteger(game.away_score) &&
    game.home_score > 0 && game.away_score > 0 && game.home_score !== game.away_score;
  return {
    game_id:game.game_id, date:game.game_date, tipoff:game.tipoff_utc, status:game.status,
    home_id:game.home_id, away_id:game.away_id, home:game.home_team, away:game.away_team,
    home_abbr:game.home_abbreviation, away_abbr:game.away_abbreviation,
    final:final ? {home:game.home_score,away:game.away_score} : null,
    neutral_site:game.neutral_site,season_type:game.season_type,cup_final:game.cup_final,
    win:null, score:null, darko:{win:null,score:null}
  };
}

export async function readArchive(db,month,today,bundle=null) {
  const from = month === firstMonth ? ARCHIVE_START : `${month}-01`;
  const through = today.slice(0,7) === month ? today : `${month}-31`;
  const output = {start:ARCHIVE_START, regular_season_end:REGULAR_SEASON_END, today, month, games:[]};
  if (today < from) return output;

  const {results:snapshots} = await db.prepare(`
    SELECT payload FROM cache WHERE key BETWEEN ? AND ? AND payload IS NOT NULL ORDER BY key
  `).bind(`schedule:${from}`,`schedule:${through}`).all();
  const scheduled = snapshots.flatMap(row => JSON.parse(row.payload));
  const [year,monthNumber] = month.split('-').map(Number);
  // An Eastern game date can extend into the following UTC day.
  const utcEnd = new Date(Date.UTC(year,monthNumber,2)).toISOString().slice(0,10);
  const {results:observed} = await db.prepare(`SELECT game_id,tipoff_utc,home_id,away_id,status,result
    FROM observed_games WHERE tipoff_utc >= ? AND tipoff_utc < ? ORDER BY last_seen_at
  `).bind(`${from}T00:00:00`,utcEnd).all();
  const games = new Map(scheduled.map(game => [game.game_id,compactGame(game)]));
  for (const row of observed) {
    const saved = games.get(row.game_id);
    if (saved && (!row.result || saved.final)) continue;
    const game = row.result ? JSON.parse(row.result) : {...row,game_date:nyDate(row.tipoff_utc)};
    if (saved && game.status !== 'STATUS_FINAL' && game.tipoff_utc !== saved.tipoff) continue;
    games.set(game.game_id,compactGame(game));
  }
  const outside = await readCache(db,outsideKey(month));
  for (const game of outside?.data ?? []) games.set(game.game_id,compactGame(game));
  // Monthly ESPN finals also recover games that were never captured before tipoff.
  const {results:finals} = await db.prepare(`SELECT payload FROM results
    WHERE game_date BETWEEN ? AND ? OR game_id IN (SELECT value FROM json_each(?))
  `).bind(from,through,JSON.stringify([...games.keys()])).all();
  for (const row of finals) {
    const game = JSON.parse(row.payload);
    games.set(game.game_id,compactGame(game));
  }
  output.games = [...games.values()].filter(game => game.date >= from && game.date <= through)
    .sort((a,b) => a.tipoff.localeCompare(b.tipoff) || a.game_id.localeCompare(b.game_id));
  if (!output.games.length) return output;

  const {results:forecasts} = await db.prepare(`SELECT model_id,game_id,home_id,away_id,issued_at,tipoff_utc,target,forecast
    FROM forecasts WHERE game_id IN (SELECT value FROM json_each(?))
    AND json_extract(source,'$.coverage_verified') = 1
    ORDER BY issued_at DESC, horizon DESC, model_id DESC
  `).bind(JSON.stringify(output.games.map(game => game.game_id))).all();
  for (const saved of forecasts) {
    const game = games.get(saved.game_id);
    const target = saved.model_id.startsWith('cloudflare-darko-v1:') ? game.darko : game;
    const issued = Date.parse(saved.issued_at);
    if (target[saved.target] || saved.home_id !== game.home_id || saved.away_id !== game.away_id ||
      !(issued < Date.parse(game.tipoff) && issued < Date.parse(saved.tipoff_utc))) continue;
    const value = JSON.parse(saved.forecast);
    if (saved.target === 'win' && Number.isFinite(value.probability) && value.probability >= 0 && value.probability <= 1) {
      target.win = {probability:value.probability, issued:saved.issued_at};
    }
    if (saved.target === 'score' && [value.home_points,value.away_points,value.total,value.margin].every(Number.isFinite)) {
      target.score = {home:value.home_points, away:value.away_points, total:value.total, margin:value.margin, issued:saved.issued_at};
    }
  }
  if(bundle) {
    const {results:rows} = await db.prepare(`SELECT payload,retrieved_at,error FROM cache
      WHERE key BETWEEN ? AND ? AND payload IS NOT NULL`).bind(`darko:${from}`,`darko:${through}`).all();
    const snapshots = new Map(rows.map(row=>({...row,data:JSON.parse(row.payload)})).map(row=>[row.data.date,row]));
    for(const game of output.games) {
      if(game.darko.win || game.darko.score || typeof game.neutral_site!=='boolean') continue;
      const snapshot = snapshots.get(game.date), stamp=Date.parse(snapshot?.retrieved_at);
      if(!(stamp<Date.parse(game.tipoff))) continue;
      if(snapshot.data.model_id!=='darko_rotation_preview_v1'&&snapshot.data.date!=='2026-11-06') continue;
      // Earlier preview releases kept inputs only. Rebuild those with an explicit label.
      const result=darkoPrediction(bundle,{...game,game_date:game.date},snapshot,stamp);
      if(!result.available) continue;
      game.darko={reconstructed:true,inputs_saved:snapshot.retrieved_at,
        win:{probability:result.probability},
        score:{home:result.score.home_points,away:result.score.away_points,total:result.score.total,margin:result.score.margin}};
    }
  }
  return output;
}
