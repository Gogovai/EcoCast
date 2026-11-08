// EcoCast Live Recording Helper
// Loaded from index.html. Provides MediaRecorder for host audio capture.

(function() {
  'use strict';

  var recorder = null;
  var chunks = [];
  var mimeType = '';
  var startTime = 0;
  var pausedAt = 0;
  var pausedTotal = 0;

  // Expose to Dart via window.__ecocast_rec.
  window.__ecocast_rec = {
    // Start recording from a MediaStreamTrack.
    start: function(jsTrack) {
      try {
        var stream = new MediaStream([jsTrack]);

        // Pick best MIME type.
        if (MediaRecorder.isTypeSupported('audio/webm;codecs=opus')) {
          mimeType = 'audio/webm;codecs=opus';
        } else if (MediaRecorder.isTypeSupported('audio/webm')) {
          mimeType = 'audio/webm';
        } else if (MediaRecorder.isTypeSupported('audio/ogg;codecs=opus')) {
          mimeType = 'audio/ogg;codecs=opus';
        } else if (MediaRecorder.isTypeSupported('audio/mp4')) {
          // Safari frequently supports MP4/AAC recording but not WebM/OGG.
          mimeType = 'audio/mp4';
        } else {
          console.error('[LiveRecorder] No supported MIME type');
          return false;
        }

        chunks = [];
        pausedAt = 0;
        pausedTotal = 0;
        recorder = new MediaRecorder(stream, { mimeType: mimeType });

        recorder.ondataavailable = function(e) {
          if (e.data && e.data.size > 0) {
            chunks.push(e.data);
          }
        };

        recorder.onerror = function(e) {
          console.error('[LiveRecorder] Recorder error:', e);
        };

        recorder.start(1000); // Collect data every second
        startTime = Date.now();
        console.log('[LiveRecorder] Started, mimeType=' + mimeType);
        return true;
      } catch (err) {
        console.error('[LiveRecorder] Start failed:', err);
        return false;
      }
    },

    // Stop recording. Returns a Promise<{bytes: number[], duration: number, mimeType: string}>.
    stop: function() {
      return new Promise(function(resolve, reject) {
        if (!recorder || recorder.state === 'inactive') {
          resolve(null);
          return;
        }

        recorder.onstop = function() {
          var duration = Math.round(
            (Date.now() - startTime - pausedTotal) / 1000
          );
          console.log('[LiveRecorder] Stopped, chunks=' + chunks.length + ', duration=' + duration + 's');

          if (chunks.length === 0) {
            resolve(null);
            return;
          }

          var blob = new Blob(chunks, { type: mimeType });
          var reader = new FileReader();
          reader.onloadend = function() {
            var arrayBuffer = reader.result;
            var uint8 = new Uint8Array(arrayBuffer);
            // Convert to plain JS array for Dart interop.
            var arr = [];
            for (var i = 0; i < uint8.length; i++) {
              arr.push(uint8[i]);
            }
            resolve({
              bytes: arr,
              duration: duration,
              mimeType: mimeType
            });
          };
          reader.onerror = function() {
            console.error('[LiveRecorder] FileReader error:', reader.error);
            reject(reader.error);
          };
          reader.readAsArrayBuffer(blob);
        };

        recorder.stop();
      });
    },

    // Pause an in-flight recording. Audio recorded while paused is dropped
    // and the recording resumes exactly where it left off.
    pause: function() {
      try {
        if (!recorder || recorder.state !== 'recording') return false;
        recorder.pause();
        pausedAt = Date.now();
        console.log('[LiveRecorder] Paused');
        return true;
      } catch (err) {
        console.error('[LiveRecorder] Pause failed:', err);
        return false;
      }
    },

    // Resume after pause.
    resume: function() {
      try {
        if (!recorder || recorder.state !== 'paused') return false;
        recorder.resume();
        // Paused time must not count toward the recording duration.
        if (pausedAt > 0) {
          pausedTotal += Date.now() - pausedAt;
          pausedAt = 0;
        }
        console.log('[LiveRecorder] Resumed');
        return true;
      } catch (err) {
        console.error('[LiveRecorder] Resume failed:', err);
        return false;
      }
    },

    // Check if recording is supported.
    isSupported: function() {
      return typeof MediaRecorder !== 'undefined';
    },

    // Get current recording duration in seconds (paused time excluded).
    getDuration: function() {
      if (!recorder || recorder.state === 'inactive') return 0;
      var paused = pausedTotal;
      if (recorder.state === 'paused' && pausedAt > 0) {
        paused += Date.now() - pausedAt;
      }
      return Math.round((Date.now() - startTime - paused) / 1000);
    }
  };

  console.log('[LiveRecorder] Helper loaded, supported=' + (typeof MediaRecorder !== 'undefined'));
})();
