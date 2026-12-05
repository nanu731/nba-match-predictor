// Browser-only QA fixtures never enter the forecast database.
import assert from 'node:assert/strict';
import {chromium} from 'playwright';

const now=Date.now(),at=new Date(now).toISOString();
const date=new Intl.DateTimeFormat('en-CA',{timeZone:'America/New_York'}).format(new Date(now));
const tipoff=new Date(now+3*3600000).toISOString();
function game(id,state,{home=110,away=100,team=.45,market=.6,darko=.7}={}) {
  return {game_id:id,date,tipoff,home_id:'1',away_id:'27',home:'Atlanta Hawks',away:'Washington Wizards',
    home_abbr:'ATL',away_abbr:'WSH',overtime:false,final:state==='saved'?{home,away}:null,
    watch:{state,in_cohort:state!=='outside',valid_until:new Date(now+120000).toISOString(),reason:'QA missing input',snapshot:{
      issued_at:at,tipoff,underdog_side:'away',market_probability:market,darko_probability:darko,team_probability:team,
      team_unavailable_reason:team===null?'Verified recent Team results are missing.':null,
      source_retrieved_at:at,bookmaker:'DraftKings',away_moneyline:130,home_moneyline:-150,
      quote_time:null,source_url:'https://www.espn.com/nba/game/_/gameId/123',context:['Browser-only QA example.']}}};
}
const fixture={start:'2026-11-06',regular_season_end:'2027-04-11',today:date,month:date.slice(0,7),
  server_time:at,collection_started_at:at,protocol:'upset-watch-v1',games:[
    game('qa-saved','saved'),game('qa-team-missing','saved',{team:null,home:100,away:110}),
    game('qa-preview','preview'),game('qa-missing','unavailable'),game('qa-outside','outside')]};
fixture.games[0].watch.snapshot.evidence_version='pregame-context-v1';
fixture.games[0].watch.snapshot.evidence={form:{available:true,home_margin:6,away_margin:-1,home_games:10,away_games:8,
  observed_at:at,inputs_through:'2026-11-07'},availability:{available:true,observed_at:at,coverage:'unknown',
  home:{count:0,reports:[]},away:{count:1,reports:[{athlete:'QA injured guard',news_updated_at:at}]}}};
fixture.games.push({...game('qa-overtime','saved',{home:113,away:100}),overtime:true});
const browser=await chromium.launch({channel:'chrome',headless:true});
try {
  const page=await browser.newPage({viewport:{width:1280,height:900}});
  const errors=[];page.on('pageerror',error=>errors.push(error.message));
  let fail=false;
  const espnImages=[];
  await page.route(/^https?:\/\/(?:[^/]+\.)?espn(?:cdn)?\.com\//i,route=>{
    if(route.request().resourceType()==='image') espnImages.push(route.request().url());
    return route.abort();
  });
  await page.route('**/api/upsets*',route=>route.fulfill({status:fail?503:200,contentType:'application/json',body:JSON.stringify(fail?{error:'QA outage'}:fixture)}));
  await page.goto('http://127.0.0.1:3851/#upsets',{waitUntil:'networkidle'});
  await page.locator('#upset-view').selectOption('all');
  assert.equal(await page.locator('[data-upset-game]').count(),6);
  assert.match(await page.locator('#upset-status').innerText(),/5 eligible games · 3 saved · 1 unavailable/);
  assert.match(await page.locator('#upset-results').innerText(),/3\s+completed/);
  await page.locator('#upset-results > details > summary').click();
  assert.match(await page.locator('#upset-results').innerText(),/1 upset win · 1 close loss · 1 other loss/);
  await page.locator('#upset-view').selectOption('close');
  assert.equal(await page.locator('[data-upset-game]').count(),1);
  assert.equal(await page.locator('[data-upset-game]').first().getAttribute('data-upset-game'),'qa-overtime');
  assert.match(await page.locator('#upset-results').innerText(),/3\s+completed/,'outcome browsing never selects the evaluation cohort');
  await page.locator('#upset-view').selectOption('wins');
  assert.equal(await page.locator('[data-upset-game]').count(),1);
  assert.equal(await page.locator('[data-upset-game]').first().getAttribute('data-upset-game'),'qa-team-missing');
  await page.locator('#upset-view').selectOption('all');
  const missing=page.locator('[data-upset-game="qa-team-missing"]');
  await missing.locator(':scope > summary').click();
  assert.match(await missing.innerText(),/Verified recent Team results are missing/);
  assert.match(await missing.innerText(),/No recent team results were saved/);
  const ot=page.locator('[data-upset-game="qa-overtime"]');
  await ot.locator(':scope > summary').click();
  assert.match(await ot.innerText(),/Close loss/);
  const displayDate=await page.locator('.archive-game-date').first().innerText();
  await page.locator('#upset-search').fill(displayDate.split(' · ')[0].replace(/^\w+, /,''));
  assert.equal(await page.locator('[data-upset-game]').count(),6);
  await page.locator('#upset-search').fill('');
  const card=page.locator('[data-upset-game="qa-saved"]');
  await card.locator(':scope > summary').click();
  assert.match(await card.innerText(),/Washington Wizards -1.0 · Atlanta Hawks \+6.0/);
  assert.match(await card.innerText(),/zero count cannot confirm a healthy roster/);
  await card.locator('details > summary').click();
  for(const locator of [card.locator(':scope > summary'),card.locator('a[href^="#archive"]')]) {
    await locator.focus();
    await page.waitForFunction(()=>!document.getElementById('refresh').disabled);
    await Promise.all([
      page.waitForResponse(response=>response.url().includes('/api/upsets')),
      page.evaluate(()=>document.getElementById('refresh').click())
    ]);
    await page.waitForFunction(()=>document.getElementById('upset-games').getAttribute('aria-busy')===null);
    assert.equal(await locator.evaluate(element=>element===document.activeElement),true);
    assert.equal(await card.evaluate(element=>element.open),true);
  }
  await page.waitForFunction(()=>!document.getElementById('refresh').disabled);
  fail=true;
  await page.evaluate(()=>document.getElementById('refresh').click());
  await page.waitForFunction(()=>document.getElementById('upset-status').textContent.includes('Refresh failed'));
  assert.equal(await page.locator('[data-upset-game]').count(),6);
  await page.setViewportSize({width:375,height:900});
  assert.ok((await page.locator('#upset-sort').boundingBox()).width>=300,'mobile ranking label needs a full row');
  assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true,'page must not overflow horizontally');
  await page.evaluate(value=>{Date.now=()=>value+180000;document.getElementById('upset-sort').dispatchEvent(new Event('change'));},now);
  const expired=page.locator('[data-upset-game="qa-preview"]');
  await expired.locator(':scope > summary').click();
  assert.match(await expired.innerText(),/preview has expired/);
  assert.equal(await expired.locator('.upset-probabilities').count(),0);
  await page.setViewportSize({width:1280,height:900});
  await page.locator('#tab-upsets').focus();
  await page.keyboard.press('ArrowRight');
  assert.equal(await page.locator('#tab-guide').getAttribute('aria-selected'),'true');
  assert.deepEqual(espnImages,[],'team views must never attempt an ESPN image request');
  assert.deepEqual(errors,[]);
  console.log('PASS: browser-only QA covers probabilities, three separate outcomes, saved context/missing history, cohorts, displayed-date search, focus/open-state preservation, failed refresh, mobile layout, preview expiry and keyboard tabs.');
} finally {await browser.close();}
