import test from 'node:test';
import assert from 'node:assert/strict';
import {loadArchiveSeason,archiveAccuracy,roundedScore,archiveCalendarDays} from '../public/archive.mjs';

const season = {start:'2026-11-06',regular_season_end:'2027-04-11'};
const game = (game_id,date) => ({game_id,date,tipoff:`${date}T22:00:00Z`});

test('rounded score adds one point to the projected winner only when rounding erases its lead',()=>{
  assert.deepEqual(roundedScore(111.8,112.3),{home:112,away:113});
  assert.deepEqual(roundedScore(112.3,111.8),{home:113,away:112});
  assert.deepEqual(roundedScore(112,112.01),{home:112,away:113});
  assert.deepEqual(roundedScore(112.6,112.4),{home:113,away:112});
  assert.deepEqual(roundedScore(108.2,115.7),{home:108,away:116});
  assert.deepEqual(roundedScore(112,112),{home:112,away:112});
});

test('model accuracy counts each model’s completed directional picks independently',()=>{
  const row=(team,darko,final)=>({win:{probability:team},darko:{win:{probability:darko}},final});
  const homeWin={home:110,away:100},homeLoss={home:100,away:110};
  const games=[row(.6,.4,homeWin),row(.4,.6,homeLoss),row(.4,.8,homeWin),
    row(.8,.8,null),row(.5,.5,homeWin),row(undefined,.4,homeLoss),row(Infinity,undefined,homeWin)];
  assert.deepEqual(archiveAccuracy(games),{correct:2,total:3});
  assert.deepEqual(archiveAccuracy(games,'darko'),{correct:2,total:4});
  assert.deepEqual(archiveAccuracy([],'darko'),{correct:0,total:0});
});

test('historical replays never inflate saved-pick accuracy and retain a separate score',()=>{
  const final={home:110,away:100};
  const games=[{win:{probability:.6,kind:'replay'},final},{win:{probability:.4},final}];
  assert.deepEqual(archiveAccuracy(games),{correct:0,total:1});
  assert.deepEqual(archiveAccuracy(games,'team','replay'),{correct:1,total:1});
});

test('full season combines each month in order, handles reschedules, and stops on the last regular-season date', async () => {
  const latest = {...season,today:'2027-04-20',month:'2027-04',games:[game('last','2027-04-11'),game('play-in','2027-04-13')]};
  const months = {
    '2026-11':[game('before','2026-11-05'),game('moved','2026-11-08'),game('opening','2026-11-06')],
    '2026-12':[game('moved','2026-12-02')],
    '2027-01':[],
    '2027-02':[game('middle','2027-02-04')],
    '2027-03':[]
  };
  const requested = [];
  const data = await loadArchiveSeason(async url=>{
    const month = new URL(url,'https://example.test').searchParams.get('month');
    requested.push(month);
    assert.ok(Object.hasOwn(months,month));
    return {month,games:months[month],coverage:{known_games:months[month].length,models:{}}};
  },latest);
  assert.deepEqual(requested,Object.keys(months));
  assert.equal(data.month,'season');
  assert.deepEqual(data.coverage_parts.map(part=>part.month),Object.keys(months));
  assert.equal(data.coverage_parts.find(part=>part.month==='2026-11').known_games,3);
  assert.deepEqual(data.games.map(({game_id,date})=>[game_id,date]),[
    ['opening','2026-11-06'],['moved','2026-12-02'],['middle','2027-02-04'],['last','2027-04-11']
  ]);
});

test('full season reuses the opening month and shows only games through today', async () => {
  const noFetch = () => assert.fail('Already loaded the only in-scope month');
  const latest = {...season,today:'2026-11-06',month:'2026-11',games:[game('opening','2026-11-06'),game('future','2026-11-07')]};
  assert.deepEqual((await loadArchiveSeason(noFetch,latest)).games,[latest.games[0]]);
  assert.deepEqual((await loadArchiveSeason(noFetch,{...latest,today:'2026-11-05'})).games,[]);
});

test('winner results score both sides, preserve even picks and show home outcomes as words', async () => {
  const {pickResult,archiveTableRows} = await import('../public/archive.mjs');
  const homeWin={home:110,away:100},homeLoss={home:100,away:110};
  assert.match(pickResult(.6,homeWin),/✓ Correct/);
  assert.match(pickResult(.4,homeLoss),/✓ Correct/);
  assert.match(pickResult(.6,homeLoss),/✗ Incorrect/);
  assert.match(pickResult(.4,homeWin),/✗ Incorrect/);
  assert.equal(pickResult(.5,homeWin),'50–50 pick');
  assert.equal(pickResult(.6,null),'Pending');
  assert.equal(pickResult(undefined,homeWin),'Unavailable');
  const html=archiveTableRows({final:homeWin,win:{probability:.6,kind:'saved'},score:{margin:1,total:209,kind:'replay'},
    darko:{win:{probability:.4,kind:'reconstructed'},score:{margin:-2,total:208,kind:'saved'}}});
  const [winRow,marginRow]=html.split('</tr>');
  assert.match(winRow,/40.0%.*Rebuilt from saved inputs.*60.0%.*Saved before tipoff.*<td>Win<\/td>/);
  assert.match(marginRow,/-2.0 pts.*Saved before tipoff.*1.0 pts.*Historical replay/);
  assert.match(winRow,/✓ Correct/);
  assert.match(winRow,/✗ Incorrect/);
  assert.doesNotMatch(winRow,/100.0%|percentage points/);
});


test('calendar weekdays, leap days and archive boundaries stay aligned',()=>{
  const october=archiveCalendarDays('2026-10','2026-10-20','2026-11-07');
  assert.equal(october.filter(day=>day===null).length,4);
  assert.equal(october.find(day=>day?.date==='2026-10-19').disabled,true);
  assert.equal(october.find(day=>day?.date==='2026-10-20').disabled,false);
  const november=archiveCalendarDays('2026-11','2026-10-20','2026-11-07');
  assert.equal(november[0].date,'2026-11-01');
  assert.equal(november.find(day=>day?.date==='2026-11-08').disabled,true);
  assert.equal(archiveCalendarDays('2028-02','2028-02-01','2028-03-01').filter(Boolean).length,29);
});

test('chart coverage distinguishes latest finals, missing model records and pending predictions',async()=>{
  const {archiveCoverage}=await import('../public/archive.mjs');
  const games=[
    {date:'2026-11-10',final:{home:100,away:90},darko:{win:{probability:.6}}},
    {date:'2026-11-11',final:{home:100,away:90},win:{probability:.7},darko:{}},
    {date:'2026-11-12',final:null,status:'STATUS_SCHEDULED',darko:{win:{probability:.8}}}
  ];
  assert.deepEqual(archiveCoverage(games,'darko'),{latestResult:'2026-11-11',latestGraded:'2026-11-10',missingLatest:1,pending:1});
  assert.equal(archiveCoverage(games,'team').latestGraded,'2026-11-11');
  games[2].final={home:100,away:90};
  assert.deepEqual(archiveCoverage(games,'darko'),{latestResult:'2026-11-12',latestGraded:'2026-11-12',missingLatest:0,pending:0});
});

test('pending saved predictions plot estimates without invented outcomes or errors',async()=>{
  const {drawChart}=await import('../public/archive.mjs');
  const points=[{index:0,label:'Finished',date:'2026-11-10',estimate:60,actual:100},
    {index:1,label:'Pending',date:'2026-11-12',estimate:70,actual:null}];
  const html=drawChart(points,'win',false,600,value=>value,false);
  assert.equal((html.match(/class="archive-dot archive-estimate/g)||[]).length,2);
  assert.equal((html.match(/class="archive-dot archive-actual/g)||[]).length,1);
  assert.match(html,/11-12/);assert.match(html,/Awaiting final score/);
  const errors=drawChart(points,'win',true,600,value=>value,false);
  assert.equal((errors.match(/class="archive-dot archive-error/g)||[]).length,1);
  for(const metric of ['win','margin','total']) {
    const pending=drawChart(points.slice(1),metric,true,600,value=>value,false);
    assert.doesNotMatch(pending,/NaN|Infinity|class="archive-dot/);
  }
});

test('rebuilt DARKO estimates remain separate from original saved accuracy',()=>{
 const games=[{final:{home:110,away:100},darko:{win:{kind:'saved',probability:.7}}},{final:{home:110,away:100},darko:{win:{kind:'reconstructed',probability:.2}}}];
 assert.deepEqual(archiveAccuracy(games,'darko'),{correct:1,total:1});
 assert.deepEqual(archiveAccuracy(games,'darko','reconstructed'),{correct:0,total:1});
});
