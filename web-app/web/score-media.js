// A real, persistent media element owns the clock. No background JS timer
// produces audio; hidden/locked pages can let the browser finish the track.
(() => {
  let audio, url, notify, primed = false;
  let mediaTitle = '', repeat = false, epoch = 0, raf = 0;
  const session = navigator.mediaSession;
  const optional = fn => { try { fn(); } catch (_) {} };
  const tick = () => { if (notify && url) {  notify('progress', audio.currentTime, audio.paused); } };
  function animate() {
    cancelAnimationFrame(raf);
    if (!document.hidden && url && !audio.paused && !audio.ended) {
      tick(); raf = requestAnimationFrame(animate);
    }
  }
  function state() {
    if (!url || !notify) return;
    optional(() => { session.playbackState = audio.paused ? 'paused' : 'playing'; });
    optional(() => {
      if (Number.isFinite(audio.duration) && audio.duration > 0)
        session.setPositionState({duration:audio.duration, position:Math.min(audio.currentTime,audio.duration), playbackRate:audio.playbackRate});
    });
    tick();
  }
  function element() {
    if (audio) return audio;
    audio = document.createElement('audio');
    audio.id = 'nwc-score-audio'; audio.preload = 'auto'; audio.hidden = true;
    audio.setAttribute('playsinline',''); document.body.append(audio);
    for (const name of ['playing','pause','seeked','durationchange']) {
      audio.addEventListener(name, () => {
        state(); animate();
      });
    }

    audio.addEventListener('timeupdate', tick);
    audio.addEventListener('ended', () => {
      if (audio.ended && url && notify) notify('ended', audio.currentTime, true);
    });
    audio.addEventListener('error', () => {
      if (url && audio.error && notify) notify('error', audio.currentTime, true);
    });
    document.addEventListener('visibilitychange', () => { state(); animate(); });
    return audio;
  }
  function prime() {
    const a = element();
    optional(() => { navigator.audioSession.type = 'playback'; });
    if (primed || url) return;
    // One short, non-looping silent frame sequence during the actual gesture.
    // Reuse this element when synthesis completes (Safari's per-element policy).
    a.src = 'data:audio/wav;base64,UklGRiwAAABXQVZFZm10IBAAAAABAAEARKwAAIhYAQACABAAZGF0YQgAAAAAAAAAAAAAAA==';
    a.play().then(() => { primed = true; }).catch(() => {});
  }
  function resume() {
    if (!url) return;
    const current = epoch;
    audio.play().catch(err => {
      if (current === epoch && err.name !== 'AbortError') {
        state(); // Leave the real play button available after an OS interruption.
      }
    });
  }
  const handlers = {
    play: resume, pause: () => audio.pause(),
    stop: () => { if (notify && url) notify('ended', audio.currentTime, true); },
    seekto: d => {
      if (Number.isFinite(audio.duration) && Number.isFinite(d.seekTime))
        audio.currentTime = Math.max(0, Math.min(d.seekTime, audio.duration));
    },
  };
  function attach(title, loop, callback) {
    element(); notify = callback; mediaTitle = title; repeat = loop;
    optional(() => { session.metadata = new MediaMetadata({
      title: mediaTitle, artist: 'NWC Player', artwork: [{src:new URL('icons/Icon-192.png', document.baseURI).href, type:'image/png'}]
    }); });
    for (const [action, fn] of Object.entries(handlers))
      optional(() => session.setActionHandler(action, fn));
  }
  async function load(wav, preserve) {
    const a = element(), id = ++epoch, old = url;
    const position = preserve ? a.currentTime : 0;
    const shouldPlay = !preserve || !a.paused;
    url = URL.createObjectURL(new Blob([wav], {type:'audio/wav'}));
    a.loop = repeat; a.src = url;
    a.load();
    if (position > 0) a.currentTime = position;
    if (old) URL.revokeObjectURL(old);
    if (shouldPlay) {
      try { await a.play(); primed = true; }
      catch (e) { if (id === epoch && !(preserve && e.name === 'AbortError')) throw e; }
    }
    if (id === epoch) { state(); animate(); }
  }
  function clear() {
    ++epoch; notify = null;
    cancelAnimationFrame(raf);
    if (audio && audio.hasAttribute('src')) {
      audio.pause(); audio.removeAttribute('src'); audio.load();
    }
    if (url) URL.revokeObjectURL(url);
    url = null;
    optional(() => { session.playbackState = 'none'; session.metadata = null; session.setPositionState(); });
    for (const action of Object.keys(handlers)) optional(() => session.setActionHandler(action, null));
  }
  window.nwcMedia = {prime, attach, load, clear, toggle() {
    if (url) { if (audio.paused) resume(); else audio.pause(); state(); }
  }};
})();
