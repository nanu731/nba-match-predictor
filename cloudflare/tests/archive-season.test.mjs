import test from 'node:test';
import assert from 'node:assert/strict';
import {loadArchiveSeason} from '../public/archive.mjs';

const season = {start:'2026-11-06',regular_season_end:'2027-04-11'};
const game = (game_id,date) => ({game_id,date,tipoff:`${date}T22:00:00Z`});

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
    return {games:months[month]};
  },latest);
  assert.deepEqual(requested,Object.keys(months));
  assert.equal(data.month,'season');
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
  assert.equal(pickResult(.5,homeWin),'Even pick');
  assert.equal(pickResult(.6,null),'Pending');
  assert.equal(pickResult(undefined,homeWin),'—');
  const html=archiveTableRows({final:homeWin,win:{probability:.6},darko:{win:{probability:.4}}});
  const winRow=html.split('</tr>')[0];
  assert.match(winRow,/<td>60.0%<\/td><td>40.0%<\/td><td>Win<\/td>/);
  assert.match(winRow,/✓ Correct/);
  assert.match(winRow,/✗ Incorrect/);
  assert.doesNotMatch(winRow,/100.0%|percentage points/);
});
