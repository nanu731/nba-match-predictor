// Browser-only examples never enter the database or prediction archive.
import assert from 'node:assert/strict';
import {chromium} from 'playwright';
const browser=await chromium.launch({channel:'chrome',headless:true});
try {
  const page=await browser.newPage({viewport:{width:1280,height:800}}),errors=[];
  page.on('pageerror',error=>errors.push(error.message));
  let fail=false,today='2026-11-09';
  const base={home:'Atlanta Hawks',away:'Boston Celtics',home_id:'1',away_id:'2',home_logo:'https://a.espncdn.com/i/teamlogos/nba/500/atl.png',
    away_logo:'https://a.espncdn.com/i/teamlogos/nba/500/bos.png',game_id:'qa-only',tipoff:'2026-11-08T23:00:00Z',
    issued_at:'2026-11-08T17:00:00Z',comparisons:7,valid_until:1};
  const quote={bookmaker:'DraftKings',value:220,article:false,source_url:'https://www.espn.com/nba/game/_/gameId/123',retrieved_at:base.issued_at};
  await page.route('**/api/picks*',route=>{
    const date=new URL(route.request().url()).searchParams.get('date')??today;
    const history=date==='2026-11-08';
    return route.fulfill({status:fail?503:200,contentType:'application/json',body:JSON.stringify(fail?{error:'Browser-only outage'}:{
      start:'2026-11-08',today,date,entries:{
        winner:{...base,category:'winner',side:'home',probability:.82,result:history?{state:'correct',label:'✓ Correct',home:112,away:108}:{state:'pending',label:'Awaiting final score'}},
        total:{...base,category:'total',projection:226,delta:6,gap:6,direction:'Over',quote,result:history?{state:'push',label:'Push',home:112,away:108}:{state:'pending',label:'Awaiting result'}},
        spread:history?null:{...base,category:'spread',side:'away',line:5,margin:1,projection:-1,gap:4,quote:{...quote,value:-5},result:{state:'incorrect',label:'✗ Incorrect',home:112,away:100}}
      }})});
  });
  await page.goto('http://127.0.0.1:3851/#picks');
  await page.locator('.pick-winner').waitFor();
  const cards=await page.locator('.daily-pick').evaluateAll(nodes=>nodes.map(node=>({y:node.getBoundingClientRect().y,x:node.getBoundingClientRect().x})));
  assert.ok(cards.every(card=>Math.abs(card.y-cards[0].y)<1),'all three populated picks share one row');
  assert.ok(cards[0].x<cards[1].x&&cards[1].x<cards[2].x);
  await page.waitForFunction(()=>!document.getElementById('moneyline-value').hidden);
  await page.screenshot({path:'/tmp/nba-picks-compact-layout.png',fullPage:true});
  assert.ok(await page.locator('#moneyline-heading').evaluate(el=>el.getBoundingClientRect().bottom<innerHeight),'moneyline heading is visible on the opening desktop screen');
  for(const summary of await page.locator('.pick-details > summary').all()) await summary.click();
  assert.deepEqual(await page.locator('[role="tab"]').allTextContents(),['Today','Picks of the Day','Players','Compare','Archive','Vegas','Upset Watch','Guide']);
  assert.equal(await page.locator('#forecast-model').innerText().then(text=>text.includes('Preview')),false);
  assert.match(await page.locator('#daily-picks').innerText(),/82.0%/,'saved picks remain displayed after their source-expiry time');
  assert.match(await page.locator('#daily-picks').innerText(),/Over 220.0/);
  assert.match(await page.locator('#daily-picks').innerText(),/more than 220 points combined/);
  assert.match(await page.locator('#daily-picks').innerText(),/loses by 4 points or fewer/);
  assert.match(await page.locator('#daily-picks').innerText(),/Projected cushion vs. spread/);
  assert.match(await page.locator('#daily-picks').innerText(),/Boston Celtics \+5.0/);
  assert.match(await page.locator('#daily-picks').innerText(),/✗ Incorrect/);
  await page.locator('.pick-source > summary').first().click();
  assert.match(await page.locator('.pick-source').first().innerText(),/DraftKings/);
  for(const summary of await page.locator('.pick-details > summary').all()) await summary.click();
  await page.screenshot({path:'/tmp/nba-picks-desktop.png',fullPage:true});
  await page.locator('#picks-date').fill('2026-11-08');await page.locator('#picks-date').dispatchEvent('change');
  await page.waitForFunction(()=>document.getElementById('picks-status').textContent.includes('Nov 08'));
  assert.match(await page.locator('#daily-picks').innerText(),/✓ Correct/);
  assert.match(await page.locator('#daily-picks').innerText(),/Push/);
  assert.match(await page.locator('#daily-picks').innerText(),/No spread pick was saved/);
  await page.locator('#picks-today').click();
  await page.waitForFunction(()=>document.getElementById('picks-date').value==='2026-11-09');
  await page.locator('#tab-players').click();today='2026-11-10';await page.locator('#tab-picks').click();
  await page.waitForFunction(()=>document.getElementById('picks-date').value==='2026-11-10');
  fail=true;await page.locator('#picks-today').click();
  await page.waitForFunction(()=>document.getElementById('picks-status').textContent.includes('Could not refresh'));
  assert.match(await page.locator('#daily-picks').innerText(),/82.0%/);
  await page.setViewportSize({width:375,height:900});
  assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true);
  assert.ok(await page.locator('#daily-picks').evaluate(el=>el.scrollWidth>el.clientWidth),'mobile keeps readable cards in a swipeable row');
  await page.screenshot({path:'/tmp/nba-picks-mobile.png',fullPage:true});
  await page.emulateMedia({reducedMotion:'reduce'});
  await page.locator('#tab-picks').focus();await page.keyboard.press('ArrowRight');
  assert.equal(await page.locator('#tab-players').getAttribute('aria-selected'),'true');
  await page.keyboard.press('ArrowLeft');assert.equal(await page.locator('#tab-picks').getAttribute('aria-selected'),'true');
  await page.setViewportSize({width:900,height:375});
  assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true);
  fail=false;base.away='<img src=x onerror="window.__unsafe=1">';quote.source_url='javascript:window.__unsafe=2';
  await page.locator('#picks-today').click();
  await page.waitForFunction(()=>document.getElementById('daily-picks').textContent.includes('<img src=x'));
  assert.equal(await page.locator('#daily-picks img[src="x"]').count(),0,'untrusted team text stays text');
  assert.equal(await page.locator('#daily-picks a[href^="javascript:"]').count(),0,'unsafe source links are omitted');
  assert.equal(await page.evaluate(()=>window.__unsafe),undefined);
  assert.match(await page.locator('#daily-picks').textContent(),/Source link unavailable/);
  assert.deepEqual(errors,[]);
  console.log('PASS: daily picks tab order, fixed expired-source selections, three model/line comparisons, result states, calendar history, Today reset, failed refresh, source disclosure, keyboard tabs, desktop/mobile/landscape reduced motion, escaped hostile text and safe source links.');
} finally {await browser.close();}
