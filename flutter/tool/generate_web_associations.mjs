#!/usr/bin/env node
// Generate verified Android/iOS HTTPS link association files only after
// the developer supplies actual release-signing identity metadata.
// Never create placeholder fingerprints or an invalid universal-link appID.
import { mkdir, writeFile } from 'node:fs/promises';
import { resolve, join } from 'node:path';

const outputDir = resolve(process.argv[2] ?? 'build/web');
const wellKnown = join(outputDir, '.well-known');
const allowedPaths = [
  '/podcast/*', '/episode/*', '/profile/*', '/live-room/*',
  '/playlist/*', '/audiobook/*', '/post/*',
];
const androidPackage = process.env.ANDROID_PACKAGE_ID || 'com.ecocast.ecocast';
const iosBundle = process.env.APPLE_BUNDLE_ID || 'com.ecocast.ecocast';

function ensurePackageId(value, label) {
  if (!/^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z][a-zA-Z0-9_]*)+$/.test(value)) {
    throw new Error(`Invalid ${label}; check the signed application ID.`);
  }
}
ensurePackageId(androidPackage, 'ANDROID_PACKAGE_ID');
ensurePackageId(iosBundle, 'APPLE_BUNDLE_ID');

const androidRaw = process.env.ANDROID_SHA256_FINGERPRINTS?.trim() ?? '';
const appleTeam = process.env.APPLE_TEAM_ID?.trim() ?? '';

if (androidRaw || appleTeam) await mkdir(wellKnown, { recursive: true });
if (androidRaw) {
  const fingerprints = [...new Set(androidRaw.split(/[\n,;]/).map(x => x.trim().toUpperCase()).filter(Boolean))];
  if (!fingerprints.length ||
      fingerprints.some(f => !/^([A-F0-9]{2}:){31}[A-F0-9]{2}$/.test(f))) {
    throw new Error('ANDROID_SHA256_FINGERPRINTS must contain actual colon-separated release signing SHA-256 values.');
  }
  await writeFile(join(wellKnown, 'assetlinks.json'), JSON.stringify([{
    relation: ['delegate_permission/common.handle_all_urls'],
    target: {
      namespace: 'android_app',
      package_name: androidPackage,
      sha256_cert_fingerprints: fingerprints,
    },
  }], null, 2));
  console.log('Android App Links association generated for signed package:', androidPackage);
} else {
  console.warn('Android App Links not configured: supply ANDROID_SHA256_FINGERPRINTS.');
}

if (appleTeam) {
  if (!/^[A-Z0-9]{10}$/.test(appleTeam)) {
    throw new Error('APPLE_TEAM_ID must be the actual 10-character Apple Developer Team ID.');
  }
  const appId = `${appleTeam}.${iosBundle}`;
  await writeFile(join(wellKnown, 'apple-app-site-association'), JSON.stringify({
    applinks: {
      details: [{
        appIDs: [appId],
        components: allowedPaths.map(path => ({ '/': path })),
      }],
    },
  }, null, 2));
  console.log('Apple Universal Links association generated for:', iosBundle);
} else {
  console.warn('Apple Universal Links not configured: supply APPLE_TEAM_ID.');
}
