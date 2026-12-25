import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';
import assert from 'node:assert/strict';
import test from 'node:test';

const source = readFileSync(new URL('../supabase/functions/livekit-room-recording/index.ts', import.meta.url), 'utf8');
const script = stripTypeScriptTypes(source.replace(/^import .*$/gm, ''));
async function start(states, host = 'host', {action = 'start', previous = false, uploaded = false} = {}) {
  let handler;
  const events = [];
  const db = {
    auth: { getUser: () => ({data: {user: {id: 'host'}}}) },
    storage: {from: () => ({
      list: async () => ({data: uploaded ? [{name:'draft.mp3',metadata:{size:3000}}] : []})
    })},
    from() { return this; }, select() { return this; }, eq() { return this; },
    maybeSingle: () => ({data: {Id:'room', Status:'live', HostCreatorId:host,
      RecordingMetadata: previous ? {egress_id:'job',egress_storage_path:'host/draft.mp3',egress_active:true} : {}}}),
    update() { events.push('saved'); return this; },
  };
  runInNewContext(script, {
    URL, Response, AbortSignal, console, setTimeout: fn => fn(),
    Deno: { serve: fn => handler = fn, env: { get: key => ({
      SUPABASE_URL:'https://example.invalid', LIVEKIT_EGRESS_S3_BUCKET:'recording-drafts',
      LIVEKIT_EGRESS_S3_MODE:'static'
    }[key] ?? 'test') } },
    createClient: () => db,
    AccessToken: class { addGrant() {} toJwt() {return 'test';} },
    fetch: async url => {
      const op = url.split('/').pop();
      events.push(op);
      return Response.json(op === 'ListEgress' ?
        {items:[{egress_id:'job', status: states.shift() ?? 0}]} : {egress_id:'job'});
    },
  });
  const response = await handler(new Request('https://example.invalid', {
    method:'POST', headers:{Authorization:'Bearer test'}, body:JSON.stringify({action,room_id:1})
  }));
  return {status:response.status, body:await response.json(), events};
}

test('wait until the recorder is active before saving metadata', async () => {
  const result = await start(['EGRESS_STARTING', 0, 1]);
  assert.equal(result.status, 200);
  assert.deepEqual(result.events, ['StartRoomCompositeEgress','ListEgress','ListEgress','ListEgress','saved']);
});
test('abort and timeout do not produce a false recording or expose the provider', async () => {
  for (const state of [5, 'EGRESS_FAILED', 'EGRESS_STARTING']) {
    const result = await start([state]);
    assert.equal(result.status, 500);
    assert.equal(result.events.includes('saved'), false);
    assert.equal(result.events.at(-1), 'StopEgress');
    assert.doesNotMatch(result.body.error, /livekit|egress|supabase/i);
  }
});
test('a listener cannot start recording', async () => {
  const result = await start([1], 'another');
  assert.equal(result.status, 403);
  assert.deepEqual(result.events, []);
});

test('an active recording is reused, while a recoverable upload stays protected', async () => {
  const active = await start([1], 'host', {previous:true});
  assert.equal(active.body.already_recording, true);
  assert.deepEqual(active.events, ['ListEgress']);
  const recovery = await start([5], 'host', {previous:true,uploaded:true});
  assert.equal(recovery.status, 409);
  assert.deepEqual(recovery.events, ['ListEgress']);
  const retry = await start([5,1], 'host', {previous:true});
  assert.equal(retry.status, 200);
  assert.deepEqual(retry.events, ['ListEgress','StartRoomCompositeEgress','ListEgress','saved']);
});
test('stop stays pending until private storage has a file and retries safely', async () => {
  const pending = await start([2], 'host', {action:'stop',previous:true});
  assert.equal(pending.status, 202);
  assert.equal(pending.body.pending, true);
  assert.deepEqual(pending.events, ['StopEgress','ListEgress']);
  const ready = await start([], 'host', {action:'stop',previous:true,uploaded:true});
  assert.equal(ready.status, 200);
  assert.equal(ready.body.storage_path, 'host/draft.mp3');
  assert.equal(ready.body.mime_type, 'audio/mpeg');
  assert.deepEqual(ready.events, ['saved']);
});
