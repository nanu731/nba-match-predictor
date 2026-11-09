import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import test from 'node:test';
import worker from '../src/worker.mjs';

async function details() {
  // Methodology remains readable even while the live database is unavailable.
  const response=await worker.fetch(new Request('https://predictor.test/api/model'),{});
  assert.equal(response.status,200);
  return response.json();
}
const close=(actual,expected)=>assert.ok(Math.abs(actual-expected)<1e-9,`${actual} != ${expected}`);

test('public guide weights reconstruct independent R win and score outputs in the displayed units',async()=>{
  const model=await details();
  const fixtures=JSON.parse(await readFile(new URL('./model-fixtures.json',import.meta.url),'utf8'));
  assert.equal(model.win.method,'logistic');assert.equal(model.score.method,'ols');
  for(const {expected} of fixtures.cases) {
    const f=expected.features;
    const inputs=[f.home,f.rating_diff*4,f.margin_diff*15,f.rest_diff*7,f.b2b_diff];
    if(expected.available) {
      const evidence=inputs.reduce((sum,value,i)=>sum+value*model.win.weights[i],0);
      close(Math.min(1-1e-6,Math.max(1e-6,1/(1+Math.exp(-evidence)))),expected.probability);
    }
    if(expected.score.available) {
      const total=model.score.total_intercept+model.score.total_slope*f.scoring_environment;
      const margin=inputs.reduce((sum,value,i)=>sum+value*model.score.margin_weights[i],0);
      close(total,expected.score.total);close(margin,expected.score.margin);
      close((total+margin)/2,expected.score.home_points);close((total-margin)/2,expected.score.away_points);
    }
  }
});

test('each requested introductory Guide explanation has exactly four sentences',async()=>{
  const html=await readFile(new URL('../public/index.html',import.meta.url),'utf8');
  const segmenter=new Intl.Segmenter('en',{granularity:'sentence'});
  for(const id of ['guide-win-chance','guide-projected-score','guide-why-pick']) {
    const text=html.match(new RegExp(`<p id="${id}">([^<]+)</p>`))?.[1];
    assert.ok(text,`Missing ${id}`);
    assert.equal([...segmenter.segment(text)].length,4,id);
  }
  assert.match(html,/<details id="model-guide"[^>]*>\s*<summary>How the model works<\/summary>/);
});

test('Guide season accuracy agrees with saved selected-model predictions and excludes even picks',async()=>{
  const html=await readFile(new URL('../public/index.html',import.meta.url),'utf8');
  const selection=JSON.parse(await readFile(new URL('../../data/model_selection.json',import.meta.url),'utf8'));
  const csv=await readFile(new URL('../../data/benchmark_predictions.csv',import.meta.url),'utf8');
  // These artifact columns contain no embedded commas or escaped quotes.
  const [header,...rows]=csv.trim().split(/\r?\n/).map(line=>line.split(',').map(value=>value.replace(/^"|"$/g,'')));
  const predictions=rows.map(values=>{
    assert.equal(values.length,header.length);
    return Object.fromEntries(header.map((key,i)=>[key,values[i]]));
  }).filter(row=>row.model===selection.selected_model);
  for(const season of ['2024','2025']) {
    const games=predictions.filter(row=>row.season===season);
    assert.ok(games.length>0);
    for(const game of games) {
      assert.ok(Number.isFinite(Number(game.probability)));
      assert.ok(['0','1'].includes(game.home_win));
    }
    const picks=games.filter(row=>Number(row.probability)!==.5);
    const correct=picks.filter(row=>(Number(row.probability)>.5)===(row.home_win==='1')).length;
    const row=html.match(new RegExp(`<tr data-accuracy-season="${season}">(.+?)</tr>`))?.[1];
    assert.ok(row);
    assert.ok(row.includes(`${correct.toLocaleString('en-US')} / ${picks.length.toLocaleString('en-US')}`));
    assert.ok(row.includes(`${(100*correct/picks.length).toFixed(1)}%`));
    assert.ok(games.every(game=>game.split===(season==='2024'?'validation':'holdout')));
  }
  assert.equal(predictions.filter(row=>row.season==='2023').length,0);
  assert.match(html,/<tr data-accuracy-season="2023">.*Not tested<\/td><td>Training season<\/td><\/tr>/);
  for(const season of ['2024','2025']) {
    assert.match(html,new RegExp(`<tr data-accuracy-season="${season}">.*<td>Not tested</td><td>.*</td></tr>`));
  }
});
