const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');

test('stage recognition uses only the supplied tracks, delivers final phrases and releases audio', async () => {
  let recognizer, mixedTrack, connections = 0, aborted = false;
  class Engine {
    static async available() { return 'available'; }
    constructor() { recognizer = this; }
    start(track) { assert.equal(track, mixedTrack); }
    abort() { aborted = true; }
  }
  Engine.prototype.processLocally = false;
  class Audio {
    createMediaStreamDestination() {
      mixedTrack = {stop() {}};
      return {stream: {getTracks: () => [mixedTrack], getAudioTracks: () => [mixedTrack]}};
    }
    createMediaStreamSource() {
      return {connect() { connections++; }, disconnect() { connections--; }};
    }
    async resume() {}
    async close() {}
  }
  const context = {window: {SpeechRecognition: Engine}, AudioContext: Audio,
    MediaStream: class {}, setInterval, clearInterval};
  vm.runInNewContext(fs.readFileSync(path.join(__dirname, '../web/stage_speech.js'), 'utf8'), context);
  const api = context.window.ecoStageSpeech;
  const phrases = [];
  try {
    const tracks = [{readyState:'live',enabled:true},{readyState:'live',enabled:true}];
    assert.equal(await api.start(() => tracks, text => phrases.push(text), () => {}), '');
    assert.equal(connections, 2);
    assert.equal(recognizer.processLocally, true);
    recognizer.onresult({resultIndex:0,results:[{0:{transcript:'mat 3 4'},isFinal:true}]});
    assert.deepEqual(phrases,['mat 3 4']);
  } finally { api.stop(); }
  assert.equal(aborted, true);
  assert.equal(connections, 0);
  delete context.window.SpeechRecognition;
  assert.match(await api.start(() => [], () => {}, () => {}), /does not support/);
});

