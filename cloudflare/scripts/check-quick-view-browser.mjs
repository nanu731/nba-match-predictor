// Run against local static assets. No schedule feed or database is required.
import assert from 'node:assert/strict';
import { chromium } from 'playwright';

const browser = await chromium.launch({ channel: 'chrome' });
try {
  const page = await browser.newPage({ reducedMotion: 'reduce' });
  const now = new Date().toISOString();
  const data = [0, 99, null].map((score, i) => ({
    game_id: String(i + 100), tipoff_utc: now, status: 'STATUS_FINAL', completed: true,
    away_id: String(i + 1), away_team: 'Visitor ' + i, away_score: score,
    home_id: String(i + 4), home_team: 'Host ' + i, home_score: 100,
  }));
  await page.route('**/api/today', route => route.fulfill({
    json: { date: now.slice(0, 10), server_time: now, schedule: { data, retrieved_at: now } },
  }));
  await page.route('**/api/context', route => route.fulfill({ status: 503 }));
  await page.goto(process.env.PREVIEW_URL ?? 'http://127.0.0.1:3848/');
  const quick = page.getByRole('button', { name: 'Quick view' });
  const sort = page.getByRole('button', { name: 'Closest finals first' });
  const rows = page.locator('[data-score-game]');
  await quick.waitFor();
  assert.equal(await rows.count(), 2);
  assert.equal(await rows.first().locator('strong').first().innerText(), '0');
  assert.ok(await page.getByText('Score unavailable', { exact: true }).isVisible());
  await sort.click();
  assert.equal(await rows.first().getAttribute('data-score-game'), '101');
  await page.selectOption('#schedule-team', '2');
  assert.equal(await rows.count(), 1);
  assert.ok(await sort.isHidden());
  await page.evaluate(() => document.documentElement.style.fontSize = '200%');
  for (const width of [320, 768, 1280]) {
    await page.setViewportSize({ width, height: 850 });
    assert.ok(await rows.evaluate(el => el.scrollWidth <= el.clientWidth));
  }
  await rows.press('Enter');
  assert.ok(await page.locator('#schedule article:focus .score-pair').isVisible());
  await quick.press('Enter');
  assert.ok(await rows.evaluate(el => document.activeElement === el));
  await page.locator('.clear-team').click();
  assert.equal(await rows.count(), 2);
} finally {
  await browser.close();
}
