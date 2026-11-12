import {readFile,writeFile,mkdir} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {chromium} from 'playwright';
import {validRatingSnapshot} from '../src/darko-refresh.mjs';
import {fanduelArticle} from '../src/vegas.mjs';

const root=fileURLToPath(new URL('../../',import.meta.url));
const work=new URL('../.wrangler/darko-refresh/',import.meta.url);
const endpoint='https://nbapredictions.happybuddha1008.workers.dev/api/automation/darko';
const clock=()=>new Date().toISOString();
const log=message=>console.log(message);

async function identity() {
  const url=new URL(process.env.ACTIONS_ID_TOKEN_REQUEST_URL);
  url.searchParams.set('audience',endpoint);
  const response=await fetch(url,{headers:{Authorization:`Bearer ${process.env.ACTIONS_ID_TOKEN_REQUEST_TOKEN}`},signal:AbortSignal.timeout(15000)});
  if(!response.ok) throw new Error('GitHub workflow identity is unavailable.');
  const value=(await response.json()).value;
  if(typeof value!=='string') throw new Error('GitHub returned no workflow identity.');
  return value;
}
async function automation(method,data) {
  const response=await fetch(endpoint,{method,headers:{Authorization:`Bearer ${await identity()}`,'Content-Type':'application/json'},
    body:data?JSON.stringify(data):undefined,signal:AbortSignal.timeout(45000)});
  if(!response.ok) throw new Error(`DARKO publication API returned HTTP ${response.status}.`);
  return response.json();
}

async function download() {
  const browser=await chromium.launch({headless:true});
  try {
    const page=await browser.newPage({acceptDownloads:true,locale:'en-US'});
    page.setDefaultTimeout(20000);
    await page.goto('https://www.darko.app/',{waitUntil:'networkidle',timeout:30000});
    const text=await page.getByText(/Ratings through/).first().textContent();
    const label=text?.match(/Ratings through ([A-Za-z]+ \d{1,2}, \d{4})\./)?.[1];
    if(!label||!Number.isFinite(Date.parse(label+' 12:00:00 GMT'))) throw new Error('DARKO source date is missing.');
    const through=new Date(Date.parse(label+' 12:00:00 GMT')).toISOString().slice(0,10);
    const [file]=await Promise.all([page.waitForEvent('download'),page.getByRole('button',{name:'Download CSV',exact:true}).first().click()]);
    const csv=new URL('leaderboard.csv',work);
    await file.saveAs(fileURLToPath(csv));
    const bytes=await readFile(csv);
    if(bytes.length<10000||bytes.length>524288) throw new Error('Unexpected DARKO CSV size.');
    const after=await page.getByText(/Ratings through/).first().textContent();
    if(after!==text) throw new Error('DARKO changed editions during download.');
    const metadata={source:'DARKO',ratings_through:through,acquired_at:clock(),sha256:createHash('sha256').update(bytes).digest('hex')};
    await writeFile(new URL('metadata.json',work),JSON.stringify(metadata));
    return {file:fileURLToPath(csv),metadata:fileURLToPath(new URL('metadata.json',work))};
  } finally {await browser.close();}
}

await mkdir(work,{recursive:true});
const cached=(await automation('GET')).rating_snapshot;
const validCached=validRatingSnapshot(cached);
let input;
let acquisitionFailed=false;
let needsDownload=!validCached||Date.now()-Date.parse(cached.acquired_at)>24*3600000||process.env.DARKO_FORCE_DOWNLOAD==='true';
if(!needsDownload) {
  try {
    const response=await fetch('https://www.darko.app/',{signal:AbortSignal.timeout(15000)});
    if(!response.ok) throw new Error('Source page unavailable.');
    const text=await response.text();
    const label=text.match(/Ratings through ([A-Za-z]+ \d{1,2}, \d{4})\./)?.[1];
    if(label) needsDownload=new Date(Date.parse(label+' 12:00:00 GMT')).toISOString().slice(0,10)>cached.ratings_through;
  } catch {log('::warning::Could not check the source edition. Reusing the validated snapshot.');}
}
if(needsDownload) {
  try {input=await download();}
  catch(error) {
    acquisitionFailed=true;
    if(!validCached) throw error;
    log('::warning::DARKO download failed. Preparing games from the previous valid source.');
  }
}
if(!input) {
  const file=new URL('ratings.json',work);
  await writeFile(file,JSON.stringify(cached));
  input={file:fileURLToPath(file)};
}
function prepare(input) {
  const args=['scripts/prepare_darko_slate.R',input.file];
  if(input.metadata) args.push(input.metadata);
  const result=spawnSync('Rscript',args,{cwd:root,encoding:'utf8',timeout:150000,maxBuffer:4*1024*1024});
  if(result.stderr) process.stderr.write(result.stderr);
  if(result.status!==0) throw new Error('DARKO slate validation failed. The published snapshot was retained.');
  const snapshot=JSON.parse(result.stdout);
  if(!validRatingSnapshot(snapshot.rating_snapshot)) throw new Error('Prepared ratings did not pass publication validation.');
  if(validCached&&snapshot.rating_snapshot.ratings_through<cached.ratings_through) throw new Error('DARKO source date regressed.');
  return snapshot;
}
let snapshot;
try {snapshot=prepare(input);}
catch(error) {
  if(!input.metadata||!validRatingSnapshot(cached)) throw error;
  log('::warning::Fresh DARKO preparation failed. Retrying the previous validated ratings with current injury reports.');
  acquisitionFailed=true;
  const file=new URL('ratings.json',work);
  await writeFile(file,JSON.stringify(cached));
  snapshot=prepare({file:fileURLToPath(file)});
}
try {
  const response=await fetch(fanduelArticle(snapshot.date),{signal:AbortSignal.timeout(15000)});
  if(!response.ok) throw new Error(`Article returned ${response.status}.`);
  const html=await response.text();
  if(html.length>1500000) throw new Error('Article is too large.');
  const embedded=html.match(/<script\b(?=[^>]*\bid=["']__NEXT_DATA__["'])[^>]*>([\s\S]*?)<\/script>/i)?.[1];
  const article=embedded&&JSON.parse(embedded)?.props?.pageProps?.article;
  if(!article) throw new Error('Article layout changed.');
  snapshot.fanduel_article={slug:article.slug,firstPublishedAt:article.firstPublishedAt,publishedDate:article.publishedDate,body:article.body};
  snapshot.fanduel_retrieved_at=clock();
} catch(error) {log(`::warning::FanDuel comparison not refreshed: ${error.message}`);}
const result=await automation('POST',snapshot);
log(JSON.stringify(result));
for(const item of result.warnings??[]) log(`::warning::DARKO published, but ${item} recovery is pending.`);
if(process.env.GITHUB_STEP_SUMMARY) await writeFile(process.env.GITHUB_STEP_SUMMARY,
  `DARKO source through ${result.ratings_through}. Prepared ${result.prepared}/${result.scheduled} pregame matchups, retained ${result.retained}.\n`);
if(result.prepared<result.scheduled) log('::warning::Some matchups are unavailable. Known missing workloads were withheld; other earlier forecasts retain their original expiry.');
if(result.vegas?.status==='unavailable') log('::warning::FanDuel comparison validation failed. Earlier valid comparisons were retained.');
if(acquisitionFailed) process.exitCode=1;
