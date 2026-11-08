// Recover genuine compatible pregame records; never create a forecast issuance.
import {DatabaseSync} from 'node:sqlite';
import {fileURLToPath} from 'node:url';
import {resolve} from 'node:path';
import bundle from '../model.json' with {type:'json'};
import {nyDate} from '../src/feeds.mjs';

export function recoverSavedPredictions(rows,model) {
  const games=new Map();
  for(const row of [...rows].sort((a,b)=>b.issued_at.localeCompare(a.issued_at))) {
    let inputs;
    try {inputs=typeof row.inputs==='string'?JSON.parse(row.inputs):row.inputs;} catch {continue;}
    const issued=Date.parse(row.issued_at),tip=Date.parse(row.tipoff_utc);
    if(row.model_id!==model.win.model_id||inputs?.coverage_verified!==true||
      !Number.isFinite(issued)||!Number.isFinite(tip)||issued>=tip||
      !Number.isFinite(row.probability)||row.probability<0||row.probability>1||
      !/^(?:[1-9]|[12][0-9]|30)$/.test(row.home_id)||!/^(?:[1-9]|[12][0-9]|30)$/.test(row.away_id)||row.home_id===row.away_id||
      nyDate(row.tipoff_utc)<'2026-10-20'||nyDate(row.tipoff_utc)>='2026-11-06') continue;
    const key=String(row.game_id),existing=games.get(key);
    if(existing&&(existing.home_id!==row.home_id||existing.away_id!==row.away_id||existing.tipoff!==row.tipoff_utc)) continue;
    const game=existing??{game_id:key,tipoff:row.tipoff_utc,home_id:row.home_id,away_id:row.away_id,win:null,score:null,source:{type:'verified_original_pregame_ledger'}};
    const provenance={model_id:row.model_id,coverage_verified:true,coverage_checked_at:inputs.coverage_checked_at??null,
      results_snapshot_times:inputs.results_snapshot_times??null,model_cutoff:inputs.model_cutoff??null,
      history_cutoff:inputs.history_cutoff??null,recent_retrieved_at:inputs.recent_retrieved_at??null};
    if(!game.win) {game.win={probability:row.probability,issued:row.issued_at};game.source.win=provenance;}
    const score=inputs.experimental_score;
    if(!game.score&&score?.available===true&&score.model_id===model.score.model_id&&score.source_model_id===model.score.model_id&&
      [score.home_points,score.away_points,score.total,score.margin].every(Number.isFinite)&&score.home_points>0&&score.away_points>0&&
      Math.abs(score.home_points+score.away_points-score.total)<1e-6&&Math.abs(score.home_points-score.away_points-score.margin)<1e-6) {
      game.score={home:score.home_points,away:score.away_points,total:score.total,margin:score.margin,issued:row.issued_at};
      game.source.score={...provenance,model_id:score.model_id,source_model_id:score.source_model_id};
    }
    games.set(key,game);
  }
  return {model_ids:{win:model.win.model_id,score:model.score.model_id},games:[...games.values()].sort((a,b)=>a.tipoff.localeCompare(b.tipoff)||a.game_id.localeCompare(b.game_id))};
}

if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)) {
  const db=new DatabaseSync(fileURLToPath(new URL('../../data/predictor.sqlite',import.meta.url)),{readOnly:true});
  try {
    const rows=db.prepare('SELECT * FROM predictions WHERE model_id=? ORDER BY issued_at DESC').all(bundle.win.model_id);
    const recovered=recoverSavedPredictions(rows,bundle);
    if(!recovered.games.length) throw new Error('No compatible verified pregame records were found; existing recovered data is unchanged.');
    const quote=value=>`'${String(value).replaceAll("'","''")}'`;
    const at=new Date().toISOString(),payload=JSON.stringify({...recovered,recovered_at:at});
    process.stderr.write(`Recovered ${recovered.games.length} genuine Team win records and ${recovered.games.filter(game=>game.score).length} score records. No DARKO records were reconstructed.\n`);
    console.log(`INSERT INTO cache(key,payload,retrieved_at,attempted_at,error) VALUES('archive-team-recovered:v1',${quote(payload)},${quote(at)},${quote(at)},NULL)
ON CONFLICT(key) DO UPDATE SET payload=excluded.payload,retrieved_at=excluded.retrieved_at,attempted_at=excluded.attempted_at,error=NULL;`);
  } finally {db.close();}
}
