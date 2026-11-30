import assert from 'node:assert/strict';
import { mkdtemp, mkdir, rm, symlink, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { checkPublicConfig, checkRelease } from './check_web_release.mjs';

async function fixture(t) {
  const root = await mkdtemp(path.join(os.tmpdir(), 'ecocast-release-'));
  t.after(() => rm(root, { recursive: true, force: true }));
  await writeFile(path.join(root, 'index.html'), '<title>EcoCast</title>');
  return root;
}

function fixtureJwt(role) {
  return [Buffer.from('{"alg":"test"}').toString('base64url'),
    Buffer.from(JSON.stringify({ role })).toString('base64url'), 'fixture'].join('.');
}

test('accepts public keys and rejects a privileged value under the public name', () => {
  const webPush = Buffer.alloc(65, 1);
  webPush[0] = 4;
  checkPublicConfig({ FCM_VAPID_KEY: webPush.toString('base64url') });
  assert.throws(() => checkPublicConfig({ FCM_VAPID_KEY: 'fixture' }), /public Web Push/);
  for (const key of ['', 'sb_publishable_fixture', fixtureJwt('anon')]) {
    checkPublicConfig({ SUPABASE_ANON_KEY: key });
  }
  for (const key of ['invalid', fixtureJwt('service_role')]) {
    assert.throws(() => checkPublicConfig({ SUPABASE_ANON_KEY: key }), /public Supabase/);
  }
});

test('prepares the Flutter build marker and verifies an ordinary release', async t => {
  const root = await fixture(t);
  await writeFile(path.join(root, '.last_build_id'), 'a'.repeat(32));
  await assert.rejects(checkRelease(root), /Forbidden release entry/);
  assert.equal(await checkRelease(root, { prepare: true }), 1);
  assert.equal(await checkRelease(root), 1);
  await writeFile(path.join(root, '.last_build_id'), 'other content');
  await assert.rejects(checkRelease(root, { prepare: true }), /Forbidden release entry/);
});

test('rejects nested dotfiles, signing files, and private content without logging its value', async t => {
  const root = await fixture(t);
  const assets = path.join(root, 'assets');
  await mkdir(assets);
  for (const file of ['.env.local', 'signing.p8', 'bundle.js.map']) {
    await writeFile(path.join(assets, file), 'fixture');
    await assert.rejects(checkRelease(root), /Forbidden release entry/);
    await rm(path.join(assets, file));
  }
  for (const value of [fixtureJwt('service_role'), 'sb_' + 'secret_' + 'x'.repeat(20), 'ux' + 'm_' + 'z'.repeat(30), 'unique synthetic value for testing']) {
    await writeFile(path.join(assets, 'app.js'), value);
    await assert.rejects(checkRelease(root, { env: { LIVEKIT_API_SECRET: 'unique synthetic value for testing' } }),
      e => e.message.includes('app.js') && !e.message.includes(value));
  }
});

test('rejects a linked directory in the public artifact', async t => {
  const root = await fixture(t);
  const outside = await fixture(t);
  await symlink(outside, path.join(root, 'linked-assets'), process.platform === 'win32' ? 'junction' : 'dir');
  await assert.rejects(checkRelease(root), /Forbidden release entry/);
});

test('omits generated Flutter entry point maps from deployment and rejects unexpected maps', async t => {
  const root = await fixture(t);
  for (const name of ['flutter.js', 'flutter_bootstrap.js', 'main.dart.js']) {
    await writeFile(path.join(root, name), 'void 0;');
    await writeFile(path.join(root, name + '.map'), '{"version":3}');
  }
  await assert.rejects(checkRelease(root), /Forbidden release entry/);
  assert.equal(await checkRelease(root, { prepare: true }), 4);
  assert.equal(await checkRelease(root), 4);
  await writeFile(path.join(root, 'unknown.js.map'), '{}');
  await assert.rejects(checkRelease(root, { prepare: true }), /Forbidden release entry/);
});
