import { lstat, readdir, readFile, unlink } from 'node:fs/promises';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

// Client configuration is embedded in the download and readable by every visitor.
function jwtPayload(token) {
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  try {
    return JSON.parse(Buffer.from(parts[1], 'base64url').toString());
  } catch {
    return null;
  }
}

export function checkPublicConfig(env) {
  const vapid = env.FCM_VAPID_KEY;
  if (vapid) {
    const bytes = Buffer.from(vapid, 'base64url');
    if (!/^[A-Za-z0-9_-]{87}=?$/.test(vapid) || bytes.length !== 65 || bytes[0] !== 4) {
      throw new Error('FCM_VAPID_KEY must be an uncompressed public Web Push key.');
    }
  }
  const key = env.SUPABASE_ANON_KEY;
  if (key && !/^sb_publishable_[A-Za-z0-9_-]+$/.test(key) && jwtPayload(key)?.role !== 'anon') {
    throw new Error('SUPABASE_ANON_KEY must be a public Supabase client key.');
  }
}

export function privateFileName(name) {
  return name.startsWith('.') ||
    /\.(?:pem|key|p8|p12|pfx|jks|keystore|env|map|sqlite3?|db|bak)$/i.test(name) ||
    /^(?:key\.properties|_netrc|id_(?:rsa|ed25519|ecdsa|dsa)|credentials(?:\.json)?|cookies|login data|application_default_credentials\.json|(?:service[-_]?account|client_secret|session_|.*-firebase-adminsdk-).*\.json)$/i.test(name);
}

const privateMarkers = [
  ['private key material', /-----BEGIN (?:[A-Z0-9 ]*PRIVATE KEY|PGP PRIVATE KEY BLOCK)-----/],
  ['server credential', /\b(?:sb_secret_[A-Za-z0-9_-]{12,}|sk_(?:live|test)_[A-Za-z0-9]{16,}|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,}|uxm_[A-Za-z0-9_-]{25,})/],
];
const serverVariables = ['SUPABASE_SERVICE_ROLE_KEY', 'SUPABASE_SECRET_KEY', 'LIVEKIT_API_SECRET',
  'FIREBASE_PRIVATE_KEY', 'PAYSTACK_SECRET_KEY', 'STRIPE_SECRET_KEY', 'VERCEL_OIDC_TOKEN'];

export async function checkRelease(root, { prepare = false, env = process.env } = {}) {
  checkPublicConfig(env);
  if (!(await lstat(root)).isDirectory()) throw new Error('Expected a web output directory.');
  if (!(await lstat(path.join(root, 'index.html'))).isFile()) throw new Error('Missing web entry point.');
  let files = 0;

  async function visit(dir) {
    for (const name of await readdir(dir)) {
      const file = path.join(dir, name);
      const location = path.relative(root, file);
      const stat = await lstat(file);
      // Flutter's Linux toolchain can emit source maps for generated web entry points.
      if (prepare && stat.isFile() && ['flutter.js.map', 'flutter_bootstrap.js.map', 'main.dart.js.map'].includes(location)
          && (await lstat(file.slice(0, -4))).isFile()) {
        await unlink(file);
        continue;
      }
      if (prepare && location === '.last_build_id' && stat.isFile() && stat.size <= 64 &&
          /^[a-f0-9]{32}\s*$/i.test(await readFile(file, 'utf8'))) {
        await unlink(file);
        continue;
      }
      if (privateFileName(name) || stat.isSymbolicLink()) throw new Error('Forbidden release entry: ' + location);
      if (stat.isDirectory()) {
        await visit(file);
        continue;
      }
      if (!stat.isFile()) throw new Error('Unsupported release entry: ' + location);
      const content = (await readFile(file)).toString('latin1');
      for (const [label, regex] of privateMarkers) {
        if (regex.test(content)) throw new Error(label + ' in ' + location);
      }
      for (const variable of serverVariables) {
        if (env[variable]?.length >= 16 && content.includes(env[variable])) {
          throw new Error('Server environment value in ' + location);
        }
      }
      for (const match of content.matchAll(/\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/g)) {
        const payload = jwtPayload(match[0]);
        if (payload && payload.role !== 'anon') throw new Error('Unexpected signed token in ' + location);
      }
      files++;
    }
  }
  await visit(root);
  return files;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try {
    const [mode, root] = process.argv.slice(2);
    if (mode === '--check-config' && !root) checkPublicConfig(process.env);
    else if (['--prepare', '--verify'].includes(mode) && root) {
      const files = await checkRelease(path.resolve(root), { prepare: mode === '--prepare' });
      console.log('Checked ' + files + ' web release files.');
    } else throw new Error('Expected --check-config, --verify DIR, or --prepare DIR.');
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
