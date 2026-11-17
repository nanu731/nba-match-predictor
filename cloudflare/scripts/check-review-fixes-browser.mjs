// New frontend with read-only current feeds and local saved-game evidence.
import assert from 'node:assert/strict';
import {chromium} from 'playwright';
const preview=process.env.PREVIEW_URL??'http://127.0.0.1:3857/';
const browser=await chromium.launch({channel:'chrome',headless:true});
try {
 const context=await browser.newContext({viewport:{width:390,height:844},reducedMotion:'reduce'}),requests=new Map(),errors=[];
 await context.route('**/api/**',async route=>{
  const url=new URL(route.request().url());assert.equal(route.request().method(),'GET');
  if(['/api/archive','/api/game','/api/schedule'].includes(url.pathname)) return route.continue();
  const key=url.pathname+url.search;
  if(!requests.has(key)) requests.set(key,context.request.get('https://nbapredictions.happybuddha1008.workers.dev'+key).then(async response=>({status:response.status(),contentType:'application/json',body:await response.text()})));
  await route.fulfill(await requests.get(key));
 });
 const page=await context.newPage();page.on('pageerror',error=>errors.push(error.message));
 await page.goto(preview+'#compare',{waitUntil:'networkidle'});
 await page.locator('#home').selectOption('13');await page.locator('#away').selectOption('9');
 await page.locator('#copy-view-link').click();assert.match(page.url(),/home=13/);
 await page.reload({waitUntil:'networkidle'});assert.equal(await page.locator('#home').inputValue(),'13');assert.equal(await page.locator('#away').inputValue(),'9');
 await page.locator('#mobile-sections').selectOption('players');await page.locator('#availability-team').selectOption('all');
 await page.locator('#reports-all').focus();await page.keyboard.press('Space');
 assert.equal(await page.evaluate(()=>document.activeElement.id),'reports-all');assert.equal(await page.locator('#reports-all').isChecked(),true);
 await page.keyboard.press('Space');assert.equal(await page.locator('#reports-all').isChecked(),false);
 await page.locator('#copy-view-link').click();await page.reload({waitUntil:'networkidle'});assert.equal(await page.locator('#availability-team').inputValue(),'all');
 await page.locator('#mobile-sections').selectOption('picks');await page.locator('#picks-date').waitFor();
 await page.waitForFunction(()=>!document.getElementById('picks-date').disabled&&document.getElementById('picks-date').min);
 const past=await page.locator('#picks-date').getAttribute('min');await page.locator('#picks-date').fill(past);await page.locator('#picks-date').dispatchEvent('change');
 await page.waitForFunction(date=>document.getElementById('betting-status').textContent.startsWith(date),past);
 await page.locator('#copy-view-link').click();await page.reload({waitUntil:'networkidle'});assert.equal(await page.locator('#picks-date').inputValue(),past);
 await page.locator('#mobile-sections').selectOption('vegas');await page.locator('#vegas-search').fill('Boston');await page.locator('#vegas-view').selectOption('completed');
 await page.locator('#copy-view-link').click();await page.reload({waitUntil:'networkidle'});assert.equal(await page.locator('#vegas-search').inputValue(),'Boston');assert.equal(await page.locator('#vegas-view').inputValue(),'completed');
 await page.locator('#mobile-sections').selectOption('upsets');await page.locator('#upset-search').fill('Boston');await page.locator('#upset-view').selectOption('all');await page.locator('#upset-sort').selectOption('difference');
 await page.locator('#copy-view-link').click();await page.reload({waitUntil:'networkidle'});assert.equal(await page.locator('#upset-search').inputValue(),'Boston');assert.equal(await page.locator('#upset-view').inputValue(),'all');assert.equal(await page.locator('#upset-sort').inputValue(),'difference');
 await page.goto(preview+'#archive',{waitUntil:'networkidle'});await page.locator('#archive-next').click();
 assert.ok(await page.locator('#archive-game-list summary').first().evaluate(el=>Math.abs(el.getBoundingClientRect().top)<200));
 assert.equal(await page.evaluate(()=>document.activeElement.tagName),'SUMMARY');
 await page.locator('#archive-metric').selectOption('margin');assert.equal(await page.locator('#archive-chart-details').getAttribute('open'),'');
 await page.setViewportSize({width:320,height:800});await page.locator('#copy-view-link').click();assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),'copy feedback must fit320px');
 assert.deepEqual(errors,[]);console.log('PASS: full shared filter state, report toggle focus, archive pagination, chart opening and320px copy feedback.');
 await Promise.allSettled(requests.values());
} finally {await browser.close();}
