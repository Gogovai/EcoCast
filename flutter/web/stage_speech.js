// Only on-device recognition is permitted for the mixed room microphones.
window.ecoStageSpeech = (() => {
  let cleanup;
  let generation = 0;
  function stop() { generation++; cleanup?.(); cleanup = undefined; }
  async function start(getTracks, onPhrase, onEnd) {
    stop();
    const current = generation;
    const Engine = window.SpeechRecognition || window.webkitSpeechRecognition;
    if (!Engine?.available || !('processLocally' in Engine.prototype))
      return 'This browser does not support on-device stage recognition. Use voice search or type a phrase.';
    const options = {langs: ['en-US'], processLocally: true};
    try {
      const availability = await Engine.available(options);
      if (availability === 'downloadable' && Engine.install) {
        if (!await Engine.install(options)) return 'The English speech pack could not be installed. You can still type a phrase.';
      } else if (availability !== 'available') {
        return 'The English speech pack is unavailable or still downloading. Try again later.';
      }
      if (generation !== current) return 'Stage recognition stopped.';
      const audio = new AudioContext();
      const mix = audio.createMediaStreamDestination();
      const sources = new Map();
      const recognition = new Engine();
      let timer;
      cleanup = () => {
        clearInterval(timer);
        recognition.onend = recognition.onerror = null;
        try { recognition.abort(); } catch {}
        for (const source of sources.values()) source.disconnect();
        for (const track of mix.stream.getTracks()) track.stop();
        void audio.close().catch(() => {});
      };
      const update = () => {
        const live = new Set(getTracks().filter(t => t.readyState === 'live' && t.enabled));
        for (const [track, source] of sources) if (!live.has(track)) {
          source.disconnect(); sources.delete(track);
        }
        for (const track of live) if (!sources.has(track)) {
          const source = audio.createMediaStreamSource(new MediaStream([track]));
          source.connect(mix); sources.set(track, source);
        }
      };
      const finish = (reason) => { if (generation === current) { stop(); onEnd(reason); } };
      await audio.resume();
      if (current !== generation) return 'Stage recognition stopped.';
      recognition.lang = 'en-US';
      recognition.processLocally = true;
      recognition.continuous = true;
      recognition.onresult = event => {
        for (let i = event.resultIndex; i < event.results.length; i++)
          if (event.results[i].isFinal) onPhrase(event.results[i][0].transcript);
      };
      recognition.onerror = () => finish('Stage recognition stopped. You can restart it in Bible.');
      recognition.onend = () => finish('Stage recognition ended.');
      update();
      timer = setInterval(() => { try { update(); } catch { finish('Stage audio is unavailable.'); } }, 1000);
      recognition.start(mix.stream.getAudioTracks()[0]);
      return '';
    } catch { if (generation === current) stop(); return 'Could not start on-device stage recognition.'; }
  }
  return {start, stop};
})();
