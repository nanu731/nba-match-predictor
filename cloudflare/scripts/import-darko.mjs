// Emit a validated D1 upsert from a permitted and locally prepared snapshot.
import {readFile} from 'node:fs/promises';
import {validDate,nyDate} from '../src/feeds.mjs';
import {darkoTeamRatings,validDarkoSnapshot} from '../src/lineup.mjs';

const files = process.argv.slice(2);
if (!files.length) throw new Error('A permitted DARKO snapshot JSON file is required.');
const now = new Date(), stamp = now.toISOString();
const snapshots = await Promise.all(files.map(async file => {
  const input = JSON.parse(await readFile(file, 'utf8'));
  return input.worker_snapshot ?? input;
}));
if (snapshots.some(snapshot => !validDate(snapshot.date) || snapshot.date !== nyDate(stamp) ||
    !validDarkoSnapshot(snapshot, now.getTime()) || !snapshot.games.length))
  throw new Error('Supply a current snapshot for today with complete game rotations.');
const earliest = key => new Date(Math.min(...snapshots.map(snapshot => Date.parse(snapshot[key])))).toISOString();
const snapshot = {source:'DARKO',date:snapshots[0].date,ratings_as_of:earliest('ratings_as_of'),
  rotation_as_of:earliest('rotation_as_of'),model_id:'darko_rotation_preview_v1',
  games:snapshots.flatMap(value => value.games)};
if (!validDarkoSnapshot(snapshot, now.getTime())) throw new Error('The combined snapshot needs unique games and valid rotations.');
const through = snapshots.map(value => value.ratings_through);
if (through.every(validDate)) snapshot.ratings_through = through.sort()[0];
snapshot.games = snapshot.games.map(({game_id,home_id,away_id,possessions,home,away}) =>
  ({game_id,home_id,away_id,possessions,ratings:darkoTeamRatings({home,away})}));
const key = `darko:${snapshot.date}`;
const payload = JSON.stringify(snapshot).replaceAll("'", "''");
console.log(`INSERT INTO cache (key,payload,retrieved_at,attempted_at,error) VALUES ('${key}','${payload}','${stamp}','${stamp}',NULL)
ON CONFLICT(key) DO UPDATE SET payload=excluded.payload,retrieved_at=excluded.retrieved_at,attempted_at=excluded.attempted_at,error=NULL
WHERE julianday(json_extract(excluded.payload,'$.rotation_as_of'))>=julianday(json_extract(cache.payload,'$.rotation_as_of'))
AND julianday(json_extract(excluded.payload,'$.ratings_as_of'))>=julianday(json_extract(cache.payload,'$.ratings_as_of'));`);
