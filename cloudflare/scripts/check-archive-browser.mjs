// Browser-only QA fixtures never enter the forecast database.
import assert from 'node:assert/strict';
import {chromium} from 'playwright';

const teams=Array.from({length:30},(_,i)=>({team_id:String(i+1),team:i===0?'Atlanta Hawks':i===1?'Boston Celtics':`QA Team ${i+1}`}));
function game(id,date,home,away,probability=.8,darkoProbability=.8) {
  const score={home:110,away:100,margin:10,total:210};
  return {game_id:id,date,tipoff:`${date}T23:00:00Z`,home_id:String(home),away_id:String(away),
    home:teams[home-1].team,away:teams[away-1].team,final:{home:110,away:100},
    win:{probability},score,darko:{win:{probability:darkoProbability},score}};
}
const months={
  '2026-10':[game('qa-oct-atl','2026-10-20',1,2),game('qa-oct-other','2026-10-21',3,4)],
  '2026-11':[game('qa-atl-home','2026-11-01',1,2,.8,.2),game('qa-atl-away','2026-11-02',3,1,.2,.8),
    ...Array.from({length:36},(_,i)=>game(`qa-other-${i}`,'2026-11-03',3,4))]
};
months['2026-10'][0].win.kind='replay';
months['2026-10'][0].score={...months['2026-10'][0].score,kind:'replay'};
const browser=await chromium.launch({channel:'chrome',headless:true});
try {
  const errors=[];let failMonth='';
  async function openArchive(metadata=teams) {
    const page=await browser.newPage({viewport:{width:1280,height:900}});
    page.on('pageerror',error=>errors.push(error.message));
    await page.route('**/app.mjs',route=>route.fulfill({contentType:'text/javascript',body:`
      import {setupArchive} from '/archive.mjs';
      window.qaTeams=${JSON.stringify(metadata)};
      const escape=value=>String(value??'').replace(/[&<>"']/g,char=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[char]));
      const archive=window.qaArchive=setupArchive({json:url=>fetch(url).then(response=>response.json()),teams:()=>window.qaTeams,
        team:id=>window.qaTeams.find(row=>row.team_id===id),escape,dateLabel:date=>date,
        empty:(title,detail)=>'<h3>'+escape(title)+'</h3><p>'+escape(detail)+'</p>'});
      document.getElementById('today').hidden=true;
      document.getElementById('archive').hidden=false;
      document.getElementById('refresh').addEventListener('click',archive.refresh);
      archive.refresh();
    `}));
    await page.route('**/api/archive*',route=>{
      const month=new URL(route.request().url()).searchParams.get('month')??'2026-11';
      if(month===failMonth) return route.abort();
      return route.fulfill({contentType:'application/json',body:JSON.stringify({start:'2026-10-20',today:'2026-11-07',
        regular_season_end:'2027-04-11',month,games:months[month]??[]})});
    });
    await page.goto(process.env.PREVIEW_URL??'http://127.0.0.1:3851',{waitUntil:'networkidle'});
    await page.waitForFunction(()=>!document.getElementById('archive-range').disabled);
    return page;
  }
  const page=await openArchive();
  assert.match(await page.locator("#archive-charts h3").first().innerText(),/^DARKO/);
  await page.locator(".archive-game").first().locator("summary").click();
  assert.equal(await page.locator(".archive-errors").first().locator("thead th").nth(1).innerText(),"DARKO estimate");
  assert.equal(await page.locator('#archive-recap + #archive-charts').isVisible(),true,'charts stay open directly below the recap');
  for(const width of [1280,375]) for(const theme of ['light','dark']) {
    await page.setViewportSize({width,height:width===1280?720:900});
    await page.evaluate(theme=>document.documentElement.dataset.theme=theme,theme);
    const mismatches=await page.evaluate(()=>[...document.querySelectorAll('table')].flatMap(table=>{
      const headings=[...table.querySelectorAll('thead tr:first-child > th')];
      return [...table.querySelectorAll('tbody tr')].flatMap(row=>[...row.children].flatMap((cell,index)=>{
        const heading=headings[index];if(!heading||cell.colSpan>1)return [];
        const a=getComputedStyle(heading),b=getComputedStyle(cell);
        const aligned=a.textAlign===b.textAlign&&a.paddingLeft===b.paddingLeft&&a.paddingRight===b.paddingRight;
        return aligned?[]:[heading.textContent+' / '+cell.textContent];
      }));
    }));
    assert.deepEqual(mismatches,[],`table headings align with values at ${width}px in ${theme} mode`);
    assert.equal(await page.locator('#archive-charts').isVisible(),true);
    if(width===1280) assert.ok(await page.locator('#archive-charts h3').first().evaluate(el=>el.getBoundingClientRect().bottom<=innerHeight-48),'chart heading and section preview fit a 720px laptop viewport');
    assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true);
  }
  await page.setViewportSize({width:1280,height:900});
  await page.locator('#archive-metric').selectOption('margin');
  assert.match(await page.locator('#archive-charts h3').first().innerText(),/margin/i);
  await page.locator('#archive-metric').selectOption('win');

  assert.equal(await page.locator('#archive-team option').count(),31,'all metadata teams are available, including teams absent from this month');
  await page.locator('#archive-next').click();
  assert.equal(await page.locator('#archive-page-count').innerText(),'31–38 of 38');
  await page.locator('#archive-team').selectOption('1');
  assert.equal(await page.locator('.archive-game').count(),2,'matches the selected team at home and away');
  assert.equal(await page.locator('#archive-pages').isVisible(),false);
  for(const figure of await page.locator('figure.archive-figure').all()) {
    assert.match(await figure.innerText(),/1 of 2 picks correct · 50.0%/);
    assert.equal(await figure.locator('.archive-hit').count(),6,'both model charts use only the two selected games');
  }
  await page.locator('#archive-search').fill('Boston');
  assert.equal(await page.locator('.archive-game').count(),1,'search combines with the selected team');
  assert.match(await page.locator('.archive-game').innerText(),/Boston Celtics at Atlanta Hawks/);
  await page.locator('#archive-search').fill('');
  await page.locator('#archive-range').selectOption('2026-10');
  await page.waitForFunction(()=>document.getElementById('archive-status').textContent.includes('1 game · 1 final'));
  assert.equal(await page.locator('#archive-team').inputValue(),'1');
  assert.match(await page.locator('.archive-game').innerText(),/2026-10-20/);
  assert.match((await page.locator('figure.archive-figure h3').allTextContents()).join(' '),/Team model · Historical replay/);
  assert.match(await page.locator('#archive-charts').innerText(),/No games in this view have a saved pregame forecast/);
  await page.locator('.archive-game > summary').click();
  assert.match(await page.locator('.archive-game').innerText(),/Historical replay was calculated after the game/);
  await page.locator('#archive-range').selectOption('season');
  await page.waitForFunction(()=>document.getElementById('archive-status').textContent.includes('3 games · 3 finals'));
  await page.locator('#archive-search').fill('2026-10-20');
  assert.equal(await page.locator('.archive-game').count(),1,'full-season date search still combines with team');
  await Promise.all([page.waitForResponse(response=>response.url().includes('/api/archive')),page.locator('#refresh').click()]);
  assert.equal(await page.locator('#archive-team').inputValue(),'1');
  assert.equal(await page.locator('#archive-search').inputValue(),'2026-10-20');
  await page.locator('#archive-search').fill('');
  await page.locator('#archive-team').selectOption('30');
  assert.match(await page.locator('#archive-game-list').innerText(),/No games match your filters[\s\S]*Choose All teams/);
  assert.equal(await page.locator('.archive-hit').count(),0);
  await page.locator('#archive-team').selectOption('all');
  assert.equal(await page.locator('#archive-page-count').innerText(),'1–30 of 40','filter changes return to the first game page');
  await page.locator('.archive-hit[data-game="31"]').first().click();
  assert.equal(await page.locator('#archive-page-count').innerText(),'31–40 of 40');
  assert.equal(await page.locator('#archive-game-31').evaluate(element=>element.open),true);
  await page.setViewportSize({width:375,height:900});
  assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true,'controls fit mobile width');
  assert.equal(await page.locator('#archive-search').getAttribute('placeholder'),'Team or matchup');
  await page.locator('#archive-calendar-button').click();
  assert.equal(await page.locator('#archive-calendar').evaluate(el=>el.matches(':popover-open')),true);
  assert.equal(await page.locator('[data-date="2026-11-08"]').isDisabled(),true);
  await page.locator('[data-date="2026-11-01"]').click();
  assert.equal(await page.locator('.archive-game').count(),1,'calendar filters the full season to one day');
  assert.match(await page.locator('#archive-date-selection').innerText(),/Nov 1, 2026/);
  await page.locator('#archive-search').fill('No such team');
  assert.equal(await page.locator('.archive-game').count(),0,'calendar combines with text search');
  await page.locator('#archive-search').fill('');
  await page.locator('#archive-calendar-button').click();
  await page.locator('[data-date="2026-11-01"]').focus();await page.keyboard.press('ArrowRight');
  assert.equal(await page.evaluate(()=>document.activeElement.dataset.date),'2026-11-02');
  await page.keyboard.press('Enter');
  assert.match(await page.locator('.archive-game').innerText(),/2026-11-02/);
  await page.locator('#archive-calendar-button').click();await page.locator('#archive-calendar-prev').click();
  assert.equal(await page.locator('[data-date="2026-10-19"]').isDisabled(),true);
  assert.equal(await page.locator('#archive-calendar-prev').isDisabled(),true);
  await page.locator('[data-date="2026-10-20"]').click();
  assert.match(await page.locator('.archive-game').innerText(),/2026-10-20/);
  await page.locator('#archive-calendar-button').click();await page.locator('#archive-date-clear').click();
  assert.equal(await page.locator('#archive-page-count').innerText(),'1–30 of 40');
  assert.equal(await page.locator('#archive-date-selection').isVisible(),false);
  await page.locator('#archive-calendar-button').click();await page.locator('[data-date="2026-11-03"]').click();
  assert.equal(await page.locator('#archive-page-count').innerText(),'1–30 of 36');
  const axisLabels=await page.locator('figure.archive-figure').first().locator('svg').first().locator('text').allTextContents();
  assert.equal(axisLabels.filter(label=>label==='11-03').length,1,'a one-day chart labels its date once');
  await page.locator('#archive-calendar-button').click();await page.locator('#archive-date-clear').click();
  await page.locator('#archive-range').selectOption('2026-11');
  await page.waitForFunction(()=>document.getElementById('archive-page-count').textContent==='1–30 of 38');
  await page.locator('#archive-calendar-button').click();await page.locator('#archive-calendar-prev').click();
  await page.locator('[data-date="2026-10-21"]').click();
  await page.waitForFunction(()=>document.getElementById('archive-range').value==='2026-10'&&document.querySelectorAll('.archive-game').length===1);
  assert.match(await page.locator('.archive-game').innerText(),/2026-10-21/,'calendar loads another month when needed');
  await page.locator('#archive-calendar-button').click();
  const popup=await page.locator('#archive-calendar').boundingBox();
  assert.ok(popup.x>=0&&popup.x+popup.width<=375&&popup.y>=0&&popup.y+popup.height<=900,'calendar fits a small phone');
  await page.screenshot({path:'/tmp/nba-archive-calendar-mobile.png',fullPage:true});
  await page.keyboard.press('Escape');
  assert.equal(await page.locator('#archive-calendar').evaluate(el=>el.matches(':popover-open')),false);
  assert.equal(await page.locator('#archive-calendar-button').evaluate(el=>el===document.activeElement),true);
  await page.setViewportSize({width:1280,height:900});await page.locator('#archive-calendar-button').click();
  await page.keyboard.press('Escape');failMonth='2026-11';
  await page.locator('#archive-calendar-button').click();await page.locator('#archive-calendar-next').click();
  await page.locator('[data-date="2026-11-02"]').click();
  await page.waitForFunction(()=>document.getElementById('archive-status').textContent.includes('Could not refresh')&&document.getElementById('archive-date-selection').textContent.includes('Oct 21'));
  assert.equal(await page.locator('#archive-range').inputValue(),'2026-10','failed month loads restore the previous month');
  assert.match(await page.locator('.archive-game').innerText(),/2026-10-21/,'failed month loads preserve the last games and calendar date');
  failMonth='';await page.locator('#archive-calendar-button').click();
  await page.screenshot({path:'/tmp/nba-archive-calendar-desktop.png',fullPage:true});
  const fallback=await openArchive([]);
  assert.equal(await fallback.locator('#archive-team option').count(),5,'archive game names populate choices when metadata is unavailable');
  await fallback.locator('#archive-team').selectOption('1');
  await fallback.evaluate(teams=>{window.qaTeams=teams;window.qaArchive.updateTeams();},teams);
  assert.equal(await fallback.locator('#archive-team option').count(),31,'late team metadata fills all choices');
  assert.equal(await fallback.locator('#archive-team').inputValue(),'1','late metadata preserves the selected team');
  assert.deepEqual(errors,[]);
  console.log('PASS: Archive team choices, home/away matching, separate replay charts, saved accuracy, combined date/search filters, pagination, retained selections, empty results, custom calendar dates/months/boundaries, keyboard selection, Escape focus return and mobile layout.');
} finally {await browser.close();}
