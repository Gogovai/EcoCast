import { launch, boot } from './helpers.mjs';

const { browser, page } = await launch();
await boot(page);

const roles = await page.evaluate(() => {
  const out = [];
  for (const el of document.querySelectorAll('[role], [aria-label], button')) {
    const role = el.getAttribute('role');
    const label = el.getAttribute('aria-label') || '';
    const tag = el.tagName.toLowerCase();
    const inner = (el.innerText || '').trim().replace(/\s+/g, ' ').slice(0, 40);
    out.push({ tag, role, label: label.slice(0, 60), inner: inner.slice(0, 40) });
  }
  return out;
});
console.log('== all role/label nodes:');
roles.forEach((r) => console.log(`  <${r.tag}> role=${r.role} label="${r.label}" text="${r.inner}"`));
console.log('count:', roles.length);

// Try clicking via role button + name
for (const sel of [
  ['role button Sign In', () => page.getByRole('button', { name: 'Sign In' }).first()],
  ['label Sign In', () => page.locator('[aria-label="Sign In"]').first()],
  ['label Sign in', () => page.locator('[aria-label="Sign in"]').first()],
]) {
  try {
    const loc = sel[1]();
    await loc.waitFor({ state: 'visible', timeout: 5000 });
    const count = await loc.count();
    const bb = await loc.boundingBox();
    console.log(`${sel[0]}: count=${count} box=${JSON.stringify(bb)}`);
  } catch (e) {
    console.log(`${sel[0]}: FAIL ${String(e).split('\n')[0]}`);
  }
}
await browser.close();
