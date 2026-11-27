const assert = require('node:assert/strict');
const { mkdtemp, rm, writeFile } = require('node:fs/promises');
const os = require('node:os');
const path = require('node:path');
const test = require('node:test');
const { createPreviewServer } = require('./serve_web');

test('preview serves assets and SPA navigation while keeping local configuration private', async t => {
  const root = await mkdtemp(path.join(os.tmpdir(), 'ecocast-preview-'));
  t.after(() => rm(root, { recursive: true, force: true }));
  await writeFile(path.join(root, 'index.html'), '<title>EcoCast</title>');
  await writeFile(path.join(root, 'app.js'), 'void 0;');
  await writeFile(path.join(root, '.local-settings'), 'fixture');
  const server = await createPreviewServer(root);
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  t.after(() => new Promise(resolve => server.close(resolve)));
  const base = 'http://127.0.0.1:' + server.address().port;
  assert.equal(await (await fetch(base + '/rooms/123')).text(), '<title>EcoCast</title>');
  assert.equal(await (await fetch(base + '/app.js')).text(), 'void 0;');
  const head = await fetch(base + '/app.js', { method: 'HEAD' });
  assert.equal(head.headers.get('x-content-type-options'), 'nosniff');
  assert.equal(await head.text(), '');
  assert.equal((await fetch(base + '/.local-settings')).status, 404);
  assert.equal((await fetch(base, { method: 'POST' })).status, 405);
});
