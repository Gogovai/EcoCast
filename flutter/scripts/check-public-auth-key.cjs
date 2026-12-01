// SUPABASE_ANON_KEY is compiled into publicly downloadable client bundles.
const key = process.env.SUPABASE_ANON_KEY;
if (key) {
  let publicKey = /^sb_publishable_[A-Za-z0-9_-]+$/.test(key);
  if (!publicKey) {
    try {
      const parts = key.split('.');
      publicKey = parts.length === 3 && parts.every(part => /^[A-Za-z0-9_-]+$/.test(part)) &&
        JSON.parse(Buffer.from(parts[1], 'base64url').toString()).role === 'anon';
    } catch {
      publicKey = false;
    }
  }
  if (!publicKey) {
    console.error('Client builds require a Supabase publishable key or legacy anon key.');
    process.exitCode = 1;
  }
}
