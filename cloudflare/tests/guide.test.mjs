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
