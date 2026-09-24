#!/usr/bin/env node
/**
 * send_test_notification.js
 *
 * Sends a test push notification to a device via Supabase's push-notify
 * edge function. Requires a valid FCM token and the Supabase anon key.
 *
 * Usage:
 *   node scripts/send_test_notification.js <fcm_token>
 *
 * Environment variables:
 *   SUPABASE_URL        — Supabase project URL
 *   SUPABASE_ANON_KEY   — Supabase anon/public key
 */

const https = require('https');

const SUPABASE_URL = process.env.SUPABASE_URL || 'https://rxhtbajuimtfnjbqhfji.supabase.co';
const SUPABASE_ANON_KEY = process.env.SUPABASE_ANON_KEY || '';

const fcmToken = process.argv[2];

if (!fcmToken) {
  console.error('Usage: node send_test_notification.js <fcm_token>');
  process.exit(1);
}

if (!SUPABASE_ANON_KEY) {
  console.error('Set SUPABASE_ANON_KEY environment variable.');
  process.exit(1);
}

const payload = JSON.stringify({
  token: fcmToken,
  title: 'EcoCast Test',
  body: 'Push notifications are working!',
  data: { type: 'test' },
});

const url = new URL(`${SUPABASE_URL}/functions/v1/push-notify`);

const req = https.request(
  {
    hostname: url.hostname,
    port: 443,
    path: url.pathname,
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
      'Content-Length': Buffer.byteLength(payload),
    },
  },
  (res) => {
    let body = '';
    res.on('data', (chunk) => (body += chunk));
    res.on('end', () => {
      console.log(`Status: ${res.statusCode}`);
      console.log(`Response: ${body}`);
    });
  },
);

req.on('error', (err) => {
  console.error('Request failed:', err.message);
  process.exit(1);
});

req.write(payload);
req.end();
