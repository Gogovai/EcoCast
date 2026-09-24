// Read-only: is ecocast.vercel.app running the latest commit?
// Marker strings introduced by recent commits:
//   cb17e2c (today): '[scripture_broadcast] parse error'
//   earlier:         'Tap to dismiss' (scripture overlay), 'p_cover_image_url'
const MARKERS = {
  'cb17e2c parse-error log': '[scripture_broadcast] parse error:',
  'scripture overlay (Tap to dismiss)': 'Tap to dismiss',
  'audio unlock banner': 'Your browser blocked autoplay',
  'cover rpc param': 'p_cover_image_url',
  'fallback icon (avatar fix)': 'Icons.person fallback never as string',
};
(async () => {
  const base = 'https://ecocast.vercel.app';
  const r = await fetch(base + '/main.dart.js', { headers: { Range: 'bytes=0-0' } });
  console.log('main.dart.js probe status:', r.status, r.headers.get('content-range') || r.headers.get('content-length'));
  console.log('age:', r.headers.get('age'), '| x-vercel-cache:', r.headers.get('x-vercel-cache'), '| date:', r.headers.get('date'));
  await r.body?.cancel?.();

  // Download full bundle once (5MB) and test markers
  const full = await fetch(base + '/main.dart.js');
  const js = await full.text();
  console.log('bundle bytes:', js.length, 'status:', full.status);
  for (const [name, s] of Object.entries(MARKERS)) {
    const i = s.indexOf(' never as string') >= 0 ? -1 : js.indexOf(s);
    console.log(`  ${i >= 0 ? 'FOUND   ' : 'MISSING '} ${name}`);
  }
  // Extra: does the bundle contain the scripture_broadcast class debugPrint verbatim?
  console.log('  parse-error marker index:', js.indexOf('[scripture_broadcast]'));
  console.log('  index.html date check:');
  const idx = await fetch(base + '/index.html');
  console.log('   status', idx.status, 'date', idx.headers.get('date'), 'etag', idx.headers.get('etag'));
})();
