// Synthetic browser fixtures never enter saved forecasts, policy training or paper results.
import assert from 'node:assert/strict';
import {chromium} from 'playwright';
const browser=await chromium.launch({channel:'chrome',headless:true});
try {
  const page=await browser.newPage({viewport:{width:1280,height:900}}),errors=[],requests=[];
  page.on('pageerror',error=>errors.push(error.message));
  const settledAppearance=()=>page.waitForFunction(()=>{
    const root=getComputedStyle(document.documentElement),rgb=name=>`rgb(${root.getPropertyValue(name).trim().slice(1).match(/../g).map(value=>parseInt(value,16)).join(', ')})`;
    return ['tab-picks','appearance','refresh','picks-today','picks-date'].every(id=>getComputedStyle(document.getElementById(id)).color===rgb('--ink'))&&
      getComputedStyle(document.getElementById('tab-today')).color===rgb('--muted')&&
      ['appearance','picks-date','picks-today'].every(id=>getComputedStyle(document.getElementById(id)).backgroundColor===rgb('--surface'));
  });
  const today='2026-11-14',stamp='2026-11-14T22:00:00Z',now=Date.parse(stamp);
  let phase='collecting',failed=false,hostile=false;
  const game=(date,side,status)=>({game_id:`qa-only-${date}-${side}`,home:hostile?'<img src=x onerror="window.__unsafe=1">':'Home fixture',away:'Away fixture',
    tipoff:`${date}T18:00:00Z`,captured_at:`${date}T17:00:00Z`,model_version:'qa-fixed-policy',
    decision:{action:'paper_candidate',reason:'Synthetic locked-policy selection.',side,bookmaker:'Fixture book',odds:side==='home'?120:-110,
      probability:side==='home'?.55:.6,home_probability:.55,decimal_odds:side==='home'?2.2:21/11,expected_return:side==='home'?.21:.6*(21/11)-1,required_decimal_odds:1.8,stake:1},
    settlement:{status,profit_units:status==='won'?1.2:-1}});
  const espnImages=[];
  await page.route(/^https?:\/\/(?:[^/]+\.)?espn(?:cdn)?\.com\//i,route=>{
    if(route.request().resourceType()==='image') espnImages.push(route.request().url());
    return route.abort();
  });
  await page.route('**/api/**',route=>{
    const url=new URL(route.request().url());requests.push(url.pathname);
    let body,status=200;
    if(url.pathname==='/api/betting') {
      const date=url.searchParams.get('date')??today;
      body={date,today,start_date:'2026-11-13',server_time:stamp,
        learning:{phase,training_games:phase==='collecting'?17:240,minimum_training_games:200,
          model_version:phase==='collecting'?null:'qa-fixed-policy',trained_at:phase==='collecting'?null:'2026-11-13T12:00:00Z',trial_ends_at:phase==='collecting'?null:'2026-12-11T12:00:00Z'},
        summary:phase==='collecting'?{selections:0,settled:0,wins:0,losses:0,voids:0,profit_units:0,staked_units:0,yield:null,pending:0}:
          {selections:4,settled:4,wins:2,losses:2,voids:0,profit_units:.4,staked_units:4,yield:.1,pending:0},
        games:phase==='collecting'?[]:[game(date,'home','won'),game(date,'away','lost'),{
          game_id:'qa-only-pass',home:'Passed home fixture',away:'Passed away fixture',tipoff:`${date}T23:00:00Z`,captured_at:stamp,
          decision:{action:'pass',reason:'Observed price falls below the required payout.',probability:.5,required_decimal_odds:2.06}}]};
      body.evidence={scope:'Synthetic browser-only selections; never recorded.',trials:[],profit_path:phase==='collecting'?[]:[
        {game_id:'qa-only-1',game_date:date,home:'Home fixture',away:'Away fixture',settled_at:stamp,profit_units:1.2,cumulative_profit_units:1.2,drawdown_units:0},
        {game_id:'qa-only-2',game_date:date,home:'Home fixture',away:'Away fixture',settled_at:stamp,profit_units:-1,cumulative_profit_units:.2,drawdown_units:1}],
        max_drawdown_units:phase==='collecting'?null:1,price_shopping:{matched_games:0,settled_selections:0,missing_reference_games:0},closing_coverage:{selected_games:0,matched_games:0,missing_games:0}};
      if(failed) {status=503;body={error:'Synthetic browser-only outage'};}
    } else if(url.pathname==='/api/moneylines') {
      body={date:today,server_time:stamp,schedule_fresh:true,books:['DraftKings'],games:[{game_id:'qa-raw',home:'Raw home fixture',away:'Raw away fixture',
        tipoff:'2026-11-15T01:00:00Z',probability:.6,valid_until:now+600000,
        quotes:{DraftKings:{bookmaker:'DraftKings',retrieved_at:stamp,valid_until:now+600000,source_url:'https://www.espn.com/nba/game/_/gameId/123',
          home:{odds:100,breakeven:.5,expected_return:.2,verdict:'positive'},away:{odds:-120,breakeven:.545,expected_return:-.267,verdict:'negative'}}}}]};
    } else {status=503;body={error:'Unrelated API intentionally unavailable in this browser test'};}
    return route.fulfill({status,contentType:'application/json',body:JSON.stringify(body)});
  });
  await page.goto((process.env.PREVIEW_URL??'http://127.0.0.1:3852/')+'#picks');
  await page.waitForFunction(()=>document.getElementById('betting-learning').textContent.includes('17 / 200'));
  assert.equal(await page.locator('.daily-pick').count(),0,'old forecast cards are replaced');
  assert.match(await page.locator('#betting-status').innerText(),/No simulated bets/);
  assert.match(await page.locator('#profit-picks').innerText(),/No real bets are placed/);
  assert.match(await page.locator('#betting-policy-details').textContent(),/does not prove profitability/);
  assert.equal(await page.locator('#betting-record').getAttribute('open'),null);
  await page.locator('#betting-record > summary').click();
  assert.match(await page.locator('#betting-summary').innerText(),/Not available yet/);
  await page.locator('#betting-record > summary').click();
  for(const width of [1280,375]) for(const theme of ['light','dark']) {
    await page.setViewportSize({width,height:width===1280?800:900});await page.locator('#appearance').selectOption(theme);await settledAppearance();
    assert.equal(await page.locator('html').getAttribute('data-theme'),theme);
    assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),`warmup ${width}px ${theme}: no page overflow`);
    if(width===1280) assert.ok(await page.locator('#moneyline-heading').evaluate(el=>el.getBoundingClientRect().bottom<innerHeight),'warmup leaves raw moneyline heading visible on desktop');
    await page.screenshot({path:`/tmp/nba-betting-warmup-${width}-${theme}.png`,fullPage:true,animations:'disabled'});
  }
  phase='evaluating';await page.locator('#picks-today').click();
  await page.waitForFunction(()=>document.querySelectorAll('#betting-games > .betting-game').length===2);
  assert.match(await page.locator('#betting-learning').innerText(),/Testing a candidate/);
  assert.match(await page.locator('#betting-games').innerText(),/Won · \+1.20 units/);
  assert.match(await page.locator('#betting-games').innerText(),/Lost · -1.00 units/);
  await page.locator('#betting-record > summary').click();
  assert.match(await page.locator('#betting-summary').innerText(),/\+0.40 units/);
  assert.match(await page.locator('#betting-summary').innerText(),/10.0%/);
  assert.match(await page.locator('#betting-games').innerText(),/saved \+120/,'saved prices survive tipoff');
  await page.locator('#betting-games > .betting-game .pick-details > summary').first().click();
  assert.match(await page.locator('#betting-games').innerText(),/price may no longer be available/);
  assert.match(await page.locator('#betting-games').innerText(),/Estimate above break-even/);
  assert.match(await page.locator('#betting-games').innerText(),/These are assumptions, not confidence intervals/);
  await page.locator('.betting-passes > summary').click();
  assert.match(await page.locator('.betting-passes').innerText(),/Observed price falls below/);
  await page.locator('#moneyline-heading').click();
  await page.locator('#moneyline-games .moneyline-game').waitFor();
  assert.match(await page.locator('#moneyline-value').innerText(),/Only bets listed above are selected/);
  assert.doesNotMatch(await page.locator('#moneyline-best').innerText(),/Highest estimated return/,'raw arithmetic must not masquerade as the selected paper policy');
  assert.doesNotMatch(await page.locator('#profit-picks').innerText(),/Raw home fixture/);
  for(const width of [1280,375]) for(const theme of ['light','dark']) {
    await page.setViewportSize({width,height:width===1280?800:900});await page.locator('#appearance').selectOption(theme);await settledAppearance();
    assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),`settled ${width}px ${theme}: no page overflow`);
    await page.screenshot({path:`/tmp/nba-betting-settled-${width}-${theme}.png`,fullPage:true,animations:'disabled'});
  }
  await page.locator('#picks-date').fill('2026-11-13');await page.locator('#picks-date').dispatchEvent('change');
  await page.waitForFunction(()=>document.getElementById('betting-status').textContent.startsWith('2026-11-13'));
  assert.equal(await page.locator('#moneyline-value').isVisible(),false,'historical policy picks do not show today’s raw prices');
  assert.match(await page.locator('#betting-games').innerText(),/Won · \+1.20 units/);
  assert.match(await page.locator('#betting-summary').innerText(),/\+0.40 units/,'all-time summary does not become a selected-date subtotal');
  await page.locator('#picks-today').click();
  await page.waitForFunction(()=>document.getElementById('picks-date').value==='2026-11-14');
  failed=true;await page.locator('#picks-today').click();
  await page.waitForFunction(()=>document.getElementById('betting-status').textContent.includes('last loaded saved records'));
  assert.match(await page.locator('#betting-games').innerText(),/saved \+120/);
  await page.locator('#picks-date').fill('2026-11-13');await page.locator('#picks-date').dispatchEvent('change');
  await page.waitForFunction(()=>document.getElementById('betting-status').textContent.includes('unavailable for this date'));
  assert.equal(await page.locator('#betting-games').innerText(),'','failure on another date must not show the previous date’s picks');
  failed=false;hostile=true;await page.locator('#picks-today').click();
  await page.waitForFunction(()=>document.getElementById('betting-games').textContent.includes('<img src=x'));
  assert.equal(await page.locator('#betting-games img').count(),0);assert.equal(await page.evaluate(()=>window.__unsafe),undefined);
  await page.emulateMedia({reducedMotion:'reduce'});
  await page.setViewportSize({width:1280,height:800});
  await page.locator('#tab-picks').focus();await page.keyboard.press('ArrowRight');
  assert.equal(await page.locator('#tab-players').getAttribute('aria-selected'),'true');
  await page.keyboard.press('ArrowLeft');assert.equal(await page.locator('#tab-picks').getAttribute('aria-selected'),'true');
  assert.ok(!requests.includes('/api/picks'),'replacement UI does not request the old three-card endpoint');
  assert.deepEqual(espnImages,[],'team views must never attempt an ESPN image request');
  assert.deepEqual(errors,[]);
  console.log('PASS: synthetic warmup, fixed won/lost paper prices, all-time accounting, passes, historical dates, Today reset, isolated failures, escaped text, keyboard tabs, and desktop/mobile light/dark layouts without page overflow.');
} finally {await browser.close();}
