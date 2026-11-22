// Browser-only fixtures do not enter live forecasts or sportsbook caches.
import assert from 'node:assert/strict';
import {chromium} from 'playwright';
import {moneylineValue} from '../src/moneyline.mjs';
const browser=await chromium.launch({channel:'chrome',headless:true});
try {
  const page=await browser.newPage({viewport:{width:1280,height:900}}),errors=[];
  page.on('pageerror',error=>errors.push(error.message));
  const now=Date.now(),date=new Date(now).toLocaleDateString('en-CA',{timeZone:'America/New_York'}),stamp=new Date(now).toISOString();
  const historyDate=new Date(now-86400000).toLocaleDateString('en-CA',{timeZone:'America/New_York'});
  let failed=false,expire=false;
  const quote=book=>({bookmaker:book,retrieved_at:stamp,updated_at:null,valid_until:expire?now-1:now+600000,
    source_url:'https://www.espn.com/nba/game/_/gameId/123',home:moneylineValue(.6,100),away:moneylineValue(.4,-120)});
  await page.route('**/api/moneylines',route=>route.fulfill({status:failed?503:200,contentType:'application/json',body:JSON.stringify({
    date,server_time:stamp,schedule_fresh:true,books:['FanDuel','DraftKings','Caesars'],games:[{
      game_id:'qa',home:'Home team',away:'Away team',tipoff:new Date(now+3600000).toISOString(),probability:.6,valid_until:now+600000,
      quotes:{FanDuel:quote('FanDuel'),DraftKings:quote('DraftKings'),Caesars:null}}]})}));
  await page.route('**/api/betting*',route=>{
    const requested=new URL(route.request().url()).searchParams.get('date')??date;
    return route.fulfill({contentType:'application/json',body:JSON.stringify({date:requested,today:date,start_date:historyDate,server_time:stamp,
      learning:{phase:'collecting',training_games:0,minimum_training_games:200},games:[],
      summary:{selections:0,settled:0,wins:0,losses:0,voids:0,profit_units:0,staked_units:0,yield:null,pending:0}})});
  });
  await page.goto((process.env.PREVIEW_URL??'http://127.0.0.1:3852/')+'#picks',{waitUntil:'networkidle'});
  assert.equal(await page.locator('#moneyline-value > details').getAttribute('open'),null);
  await page.locator('#moneyline-heading').click();
  await page.locator('.moneyline-game').waitFor();
  await page.waitForFunction(()=>document.getElementById('betting-learning').textContent.includes('0 / 200'));
  assert.equal(await page.locator('.daily-pick').count(),0,'the paper policy replaces the old forecast cards');
  assert.ok(await page.locator('#moneyline-heading').evaluate(el=>el.getBoundingClientRect().bottom<innerHeight),'empty picks reveal the moneyline heading immediately');
  assert.match(await page.locator('#moneyline-games').innerText(),/\+\$20.00/);
  assert.match(await page.locator('#moneyline-games').innerText(),/50.0% to break even/);
  assert.match(await page.locator('#moneyline-games').innerText(),/Negative model value/);
  assert.equal(await page.locator('.moneyline-missing').count(),2);
  assert.match(await page.locator('#moneyline-value').innerText(),/Only bets listed above are selected/);
  assert.doesNotMatch(await page.locator('#moneyline-best').innerText(),/Highest estimated return/);
  await page.locator('#moneyline-value .pick-source summary').click();
  assert.match(await page.locator('#moneyline-value .pick-source').innerText(),/does not confirm the price is still offered/);
  await page.screenshot({path:'/tmp/nba-moneyline-desktop.png',fullPage:true,animations:'disabled'});
  await page.setViewportSize({width:375,height:850});
  assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
  assert.ok(await page.locator('.moneyline-table').evaluate(el=>el.scrollWidth>el.clientWidth));
  await page.locator('.moneyline-table').focus();await page.keyboard.press('ArrowRight');
  await page.screenshot({path:'/tmp/nba-moneyline-mobile.png',fullPage:true,animations:'disabled'});
  await page.locator('#picks-date').fill(historyDate);await page.locator('#picks-date').dispatchEvent('change');
  await page.waitForFunction(()=>document.getElementById('moneyline-value').hidden);
  await page.locator('#picks-today').click();await page.locator('#moneyline-value').waitFor({state:'visible'});
  failed=true;await page.locator('#picks-today').click();
  await page.waitForFunction(()=>document.getElementById('moneyline-status').textContent.includes('Could not refresh'));
  assert.match(await page.locator('#moneyline-games').innerText(),/\+\$20.00/);
  failed=false;expire=true;await page.locator('#picks-today').click();
  await page.waitForFunction(()=>document.querySelectorAll('.moneyline-missing').length===6);
  assert.doesNotMatch(await page.locator('#moneyline-best').innerText(),/Highest estimated return/);
  assert.deepEqual(errors,[]);
  console.log('PASS: both-side EV, break-even percentages, missing book, source disclosure, mobile scroll, date isolation, failed-refresh retention and expired-price removal.');
} finally {await browser.close();}
