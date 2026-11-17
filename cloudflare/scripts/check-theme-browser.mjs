import assert from 'node:assert/strict';
import {chromium} from 'playwright';
const browser=await chromium.launch({channel:'chrome',headless:true});
const url=process.env.PREVIEW_URL??'http://127.0.0.1:3851/';
const luminance=hex=>{
  const rgb=hex.trim().replace('#','').match(/../g).map(x=>parseInt(x,16)/255).map(v=>v<=.04045?v/12.92:((v+.055)/1.055)**2.4);
  return .2126*rgb[0]+.7152*rgb[1]+.0722*rgb[2];
};
try {
  const context=await browser.newContext({colorScheme:'dark',viewport:{width:1280,height:800}});
  const page=await context.newPage(),errors=[];page.on('pageerror',error=>errors.push(error.message));
  await page.goto(url,{waitUntil:'networkidle'});
  const theme=()=>page.locator('html').getAttribute('data-theme');
  assert.equal(await theme(),'light');assert.equal(await page.locator('#appearance').inputValue(),'light');
  await page.locator('#appearance').selectOption('light');await page.reload({waitUntil:'networkidle'});
  assert.equal(await theme(),'light');assert.equal(await page.locator('#appearance').inputValue(),'light');
  await page.emulateMedia({colorScheme:'light'});await page.emulateMedia({colorScheme:'dark'});assert.equal(await theme(),'light');
  await page.locator('#appearance').selectOption('dark');await page.reload({waitUntil:'networkidle'});assert.equal(await theme(),'dark');
  await page.emulateMedia({colorScheme:'light'});assert.equal(await theme(),'dark');
  await page.locator('#appearance').selectOption('system');assert.equal(await theme(),'light');
  await page.emulateMedia({colorScheme:'dark'});await page.waitForFunction(()=>document.documentElement.dataset.theme==='dark');
  const other=await context.newPage();await other.goto(url,{waitUntil:'networkidle'});
  await other.locator('#appearance').selectOption('light');await page.waitForFunction(()=>document.documentElement.dataset.theme==='light');
  await other.evaluate(()=>localStorage.removeItem('nba-appearance'));
  await page.waitForFunction(()=>document.getElementById('appearance').value==='light');
  await other.close();
  for(const mode of ['light','dark']) {
    await page.locator('#appearance').selectOption(mode);
    assert.equal(await page.locator('meta[name="theme-color"]').getAttribute('content'),mode==='dark'?'#101113':'#f7f5f0');
    const colors=await page.evaluate(()=>{const style=getComputedStyle(document.documentElement);return Object.fromEntries([
      'ink','muted','paper','surface','accent','accent-ink','positive','positive-bg','negative','chart-actual','chart-error','focus','control-line','hover'
    ].map(key=>[key,style.getPropertyValue('--'+key)]));});
    for(const [foreground,background,min] of [['ink','paper',4.5],['muted','surface',4.5],['accent-ink','accent',4.5],
      ['positive','positive-bg',4.5],['negative','surface',4.5],['chart-actual','surface',3],['chart-error','surface',3],['focus','paper',3],['control-line','surface',3],['muted','hover',4.5]]) {
      const a=luminance(colors[foreground]),b=luminance(colors[background]);
      assert.ok((Math.max(a,b)+.05)/(Math.min(a,b)+.05)>=min,`${mode}: ${foreground} on ${background} contrast`);
    }
    for(const tab of await page.locator('[role="tab"]').all()) {
      await tab.click();assert.equal(await theme(),mode);
      assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
    }
    await page.locator('#tab-picks').click();
    await page.screenshot({path:`/tmp/nba-theme-${mode}.png`,animations:'disabled'});
  }
  await page.setViewportSize({width:390,height:844});
  assert.ok(await page.locator('#appearance').isVisible());
  assert.ok(await page.locator('#refresh').isVisible());
  assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
  await page.screenshot({path:'/tmp/nba-theme-mobile.png'});
  await page.evaluate(()=>localStorage.setItem('nba-appearance','invalid'));
  await page.reload({waitUntil:'networkidle'});assert.equal(await page.locator('#appearance').inputValue(),'light');
  assert.equal(await theme(),'light');
  const blocked=await browser.newContext({colorScheme:'dark'});
  await blocked.addInitScript(()=>Object.defineProperty(window,'localStorage',{get(){throw new DOMException('Blocked','SecurityError');}}));
  const restricted=await blocked.newPage();restricted.on('pageerror',error=>errors.push(error.message));
  await restricted.goto(url,{waitUntil:'networkidle'});
  assert.equal(await restricted.locator('html').getAttribute('data-theme'),'light');
  await restricted.locator('#appearance').selectOption('light');assert.equal(await restricted.locator('html').getAttribute('data-theme'),'light');
  assert.deepEqual(errors,[]);
  console.log('PASS: light default, system live changes, saved overrides/reload, cross-tab sync, invalid/blocked storage, all menus, contrast and mobile controls.');
} finally {await browser.close();}
