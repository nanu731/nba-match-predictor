import assert from 'node:assert/strict';
import {chromium} from 'playwright';

// Local assets, public read-only production snapshots. Never sends writes.
const preview=process.env.PREVIEW_URL??'http://127.0.0.1:3856/';
const production='https://nbapredictions.happybuddha1008.workers.dev';
const browser=await chromium.launch({channel:'chrome',headless:true});
const results=[],errors=[],snapshots=new Map();
let scheduleFixture='missing';
const check=async(name,run)=>{try{await run();results.push({name,pass:true});}catch(error){results.push({name,pass:false,error:error.message});}};
try {
  const context=await browser.newContext({viewport:{width:1440,height:900},reducedMotion:'reduce'});
  await context.route('**/api/**',async route=>{
    const request=route.request();
    assert.equal(request.method(),'GET','Browser checks must not mutate public APIs');
    const url=new URL(request.url()),key=url.pathname+url.search;
    if(url.pathname==='/api/schedule') {
      const current=JSON.parse((await snapshots.get('/api/today')).body),date=url.searchParams.get('date');
      const base=current.schedule.data[0];
      const fixture={...base,game_date:date,tipoff_utc:date+'T23:00:00Z',status:'STATUS_SCHEDULED',completed:false};
      for(const key of ['prediction','darko_prediction','injury_prediction','home_score','away_score']) delete fixture[key];
      await route.fulfill({contentType:'application/json',body:JSON.stringify({date,today:current.date,server_time:current.server_time,
        schedule:{data:scheduleFixture==='missing'?null:[fixture],retrieved_at:current.server_time,stale:scheduleFixture==='missing'}})});
      return;
    }
    if(!snapshots.has(key)) snapshots.set(key,context.request.get(production+key,{timeout:25000}).then(async response=>({status:response.status(),contentType:'application/json',body:await response.text()})));
    await route.fulfill(await snapshots.get(key));
  });
  const page=await context.newPage();
  page.setDefaultTimeout(15000);
  page.on('pageerror',error=>errors.push(error.message));
  const panel=async name=>assert.equal(await page.locator('#tab-'+name).getAttribute('aria-selected'),'true');
  await page.goto(preview+'#guide',{waitUntil:'domcontentloaded'});
  await check('Direct #guide opens Guide',async()=>{await page.locator('#guide').waitFor({state:'visible'});await panel('guide');});
  await check('Browser Back restores previous section',async()=>{
    await page.locator('#tab-archive').click();await panel('archive');
    await page.goBack();await page.waitForTimeout(200);await panel('guide');
  });
  await page.locator('#tab-archive').click();
  await page.locator('#archive-game-list details').first().waitFor();
  await check('Archive charts are collapsed initially',async()=>assert.equal(await page.locator('#archive-chart-details').getAttribute('open'),null));
  await check('Archive local game-details anchor preserves section',async()=>{
    await page.locator('#archive-jump').click();await page.waitForTimeout(200);await panel('archive');
  });
  await page.locator('#tab-archive').click();
  await check('Chronological chart dot still selects its newest-first game details',async()=>{
    await page.locator('#archive-chart-details > summary').click();
    const dot=page.locator('#archive-charts [data-game]').first();await dot.waitFor();
    const index=await dot.getAttribute('data-game'),label=(await dot.locator('title').textContent()).split(' · ')[0];
    await dot.click({force:true});
    const details=page.locator('#archive-game-'+index);
    assert.equal(await details.getAttribute('open'),'');
    assert.equal(await details.locator('summary strong').textContent(),label);
  });
  await check('Today after tipoff shows scores and opens the saved game',async()=>{
    await page.locator('#tab-today').click();
    const link=page.locator('#schedule a').filter({hasText:'Saved prediction'}).first();await link.waitFor();
    const href=await link.getAttribute('href'),id=new URLSearchParams(href.split('?')[1]).get('game');
    await link.click();await panel('archive');
    await page.locator(`#archive-game-list details[data-id="${id}"][open]`).waitFor();
  });
  await check('Empty upcoming upset list offers completed games',async()=>{
    await page.locator('#tab-upsets').click();await page.locator('#upset-completed').waitFor();
    await page.locator('#upset-completed').click();
    assert.equal(await page.locator('#upset-view').inputValue(),'completed');
    assert.ok((await page.locator('#upset-games').innerText()).length>100);
  });
  await check('Betting warmup is visibly simulated and zero-result history collapsed',async()=>{
    await page.locator('#tab-picks').click();
    await page.getByText(/completed games with usable data collected/).waitFor();
    assert.match(await page.locator('#picks').innerText(),/Simulated/);
    assert.equal(await page.locator('#betting-record').getAttribute('open'),null);
  });
  await check('League-news anchor stays in Players',async()=>{
    await page.locator('#tab-players').click();await page.locator('.news-jump').click();
    await page.waitForTimeout(200);await panel('players');
  });
  await check('Favorites and explicit forecast model persist; reset returns DARKO and all teams',async()=>{
    await page.locator('#tab-today').click();
    const id=await page.locator('#schedule-team option').evaluateAll(rows=>rows.find(row=>/^\d+$/.test(row.value)).value);
    await page.locator('#schedule-team').selectOption(id);if(!await page.locator('#follow-team').isVisible()) await page.locator('.team-preferences > summary').click();await page.locator('#follow-team').click();
    await page.locator('#schedule-team').selectOption('favorites');
    await page.locator('#team-model-option').locator('..').click();await page.reload({waitUntil:'networkidle'});
    assert.equal(await page.locator('#schedule-team').inputValue(),'favorites');
    assert.ok(await page.locator('#team-model-option').isChecked());
    const saved=await page.evaluate(()=>JSON.parse(localStorage.getItem('nba-view-preferences-v1')));
    assert.deepEqual(saved.favorites,[id]);
    if(!await page.locator('#reset-preferences').isVisible()) await page.locator('.team-preferences > summary').click();
    await page.locator('#reset-preferences').click();
    assert.equal(await page.locator('#schedule-team').inputValue(),'all');
    assert.ok(await page.locator('[name=forecast-model][value=darko]').isChecked());
    assert.equal(await page.locator('#schedule-team option[value=favorites]').count(),0);
  });
  await check('Archive team and search URL filters survive reload',async()=>{
    await page.locator('#tab-archive').click();await page.locator('#archive-team option').nth(1).waitFor({state:'attached'});
    const id=await page.locator('#archive-team option').nth(1).getAttribute('value');
    await page.locator('#archive-team').selectOption(id);await page.locator('#archive-search').fill('Atlanta');
    await page.waitForURL(url=>url.hash.includes('team=')&&url.hash.includes('q=Atlanta'));
    await page.reload({waitUntil:'networkidle'});await panel('archive');
    assert.equal(await page.locator('#archive-team').inputValue(),id);
    assert.equal(await page.locator('#archive-search').inputValue(),'Atlanta');
    await page.locator('#archive-search').fill('');await page.locator('#archive-team').selectOption('all');
  });
  await check('Tomorrow distinguishes missing feed and fixtures without reusing Today forecasts',async()=>{
    await page.locator('#tab-today').click();await page.locator('#schedule-tomorrow').click();
    await page.getByRole('heading',{name:'Tomorrow’s games',exact:true}).waitFor();
    assert.match(await page.locator('#schedule').innerText(),/Games unavailable/);
    assert.equal(await page.locator('#schedule .team-chance').count(),0);
    await page.locator('#schedule-today').click();scheduleFixture='fixtures';
    await page.locator('#schedule-tomorrow').click();
    await page.waitForFunction(()=>document.querySelector('#schedule-heading').textContent==='Tomorrow’s games');
    assert.doesNotMatch(await page.locator('#schedule').innerText(),/Games unavailable|No games listed/);
    assert.equal(await page.locator('#schedule .team-chance').count(),0);
    assert.match(await page.locator('#forecast-model-note').innerText(),/fixtures only/);
    await page.locator('#schedule-today').click();
  });
  await page.setViewportSize({width:390,height:844});
  await check('Mobile section selector and all sections avoid document overflow',async()=>{
    assert.ok(await page.locator('#mobile-sections').isVisible());
    for(const name of ['today','picks','players','compare','archive','vegas','upsets','guide']) {
      await page.locator('#mobile-sections').selectOption(name);await panel(name);
      assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),name+' overflows viewport');
    }
  });
  await context.unrouteAll({behavior:'wait'});
  await check('No uncaught browser errors',async()=>assert.deepEqual(errors,[]));
  console.log(JSON.stringify({results,apiSnapshots:[...snapshots.keys()]},null,2));
  if(results.some(result=>!result.pass)) process.exitCode=1;
} finally {await browser.close();}
