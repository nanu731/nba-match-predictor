// Provision public feed snapshots locally, then emit an INSERT/UPSERT-only D1 seed.
// This does not copy or modify the local R forecast ledger.
import {getPlatformProxy} from 'wrangler';
import {readFile,writeFile,mkdir} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import bundle from '../model.json' with {type:'json'};
import {predictMatchup} from '../src/model.mjs';
import {nyDate} from '../src/feeds.mjs';
import {refreshJob} from '../src/service.mjs';
import {writeCache,readCache,allResults} from '../src/store.mjs';
const root=new URL('../',import.meta.url);
const proxy=await getPlatformProxy({configPath:fileURLToPath(new URL('wrangler.jsonc',root)),persist:{path:fileURLToPath(new URL('.wrangler/state/v3',root))}});
try {
  const schema=await readFile(new URL('migrations/0001_initial.sql',root),'utf8');
  for(const statement of schema.replace(/^--.*$/gm,'').split(';').map(sql=>sql.trim()).filter(Boolean)) await proxy.env.DB.prepare(statement).run();
  const imported=new URL('.wrangler/sleeper-bootstrap.json',root);
  try {
    const cached=JSON.parse(await readFile(imported,'utf8'));
    if(Array.isArray(cached.data)&&Number.isFinite(Date.parse(cached.retrieved_at))) {
      await writeCache(proxy.env.DB,'availability',cached.data,cached.retrieved_at);
      await proxy.env.DB.prepare('UPDATE cache SET attempted_at=?,error=? WHERE key=?').bind(cached.attempted_at??cached.retrieved_at,cached.error??null,'availability').run();
      console.log('Reused the existing sourced Sleeper snapshot.');
    }
  } catch(error) {if(error.code!=='ENOENT') throw error;}
  for(const kind of ['teams','results','news','availability','schedule']) {
    const began=performance.now();await refreshJob(proxy.env.DB,bundle,kind);
    console.log(`Prepared ${kind} (${Math.round(performance.now()-began)} ms including network).`);
  }
  const states=await readCache(proxy.env.DB,'states');
  if(!states?.data||states.error) throw new Error(`Bootstrap has no verified prediction state: ${states?.error??'missing'}`);
  const date=nyDate(new Date().toISOString());
  const schedule=await readCache(proxy.env.DB,`schedule:${date}`);
  await writeFile(new URL('.wrangler/live-parity.json',root),JSON.stringify({results:await allResults(proxy.env.DB),games:schedule.data.filter(game=>game.status==='STATUS_SCHEDULED'&&typeof game.neutral_site==='boolean'&&game.season_type===2&&!game.cup_final).map(game=>({...game,prediction:predictMatchup(bundle,states.data.today,game.home_id,game.away_id,game.game_date,game.neutral_site)}))}));
  const sqlValue=value=>value===null?'NULL':`'${String(value).replaceAll("'","''")}'`;
  let sql='-- Public normalized feed data; no historical forecasts or credentials.\n';
  for(const table of ['cache','results']) {
    const {results:rows}=await proxy.env.DB.prepare(`SELECT * FROM ${table}`).all();
    for(const row of rows) {
      const columns=Object.keys(row),key=columns[0];
      sql+=`INSERT INTO ${table}(${columns.join(',')}) VALUES(${Object.values(row).map(sqlValue).join(',')}) ON CONFLICT(${key}) DO UPDATE SET ${columns.slice(1).map(column=>`${column}=excluded.${column}`).join(',')};\n`;
    }
  }
  await mkdir(new URL('.wrangler/',root),{recursive:true});
  await writeFile(new URL('.wrangler/bootstrap.sql',root),sql);
  console.log('Verified local seed ready in ignored .wrangler/bootstrap.sql.');
} finally {await proxy.dispose();}
