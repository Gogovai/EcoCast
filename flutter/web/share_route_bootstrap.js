// Keep canonical HTTPS share URLs while using Flutter Web's hash router.
// Runs before flutter_bootstrap.js so the first router frame sees the route.
(function restoreShareRoute() {
  if (window.location.hash) return;
  const path = window.location.pathname;
  const match = path.match(/^\/(podcast|episode|profile|live-room|playlist|post|audiobook|audiobooks)\/([A-Za-z0-9_@.-]+)\/?$/);
  if (!match || match[2].includes('..')) return;
  const section = match[1] === 'audiobook' ? 'audiobooks' : match[1];
  const route = '/' + section + '/' + match[2] + window.location.search;
  window.history.replaceState(window.history.state, '', '/#' + route);
})();

window.addEventListener('flutter-first-frame', () => {
  document.getElementById('launch-status')?.remove();
}, { once: true });
