// Provider boundary validation: no secrets, network, or ledger writes here.
export function positiveInteger(value: unknown, label: string): number {
  const number = Number(value);
  if (!Number.isSafeInteger(number) || number <= 0 || number > 2147483647) {
    throw new Error(`Invalid ${label}`);
  }
  return number;
}

// Provider database identifiers are not 32-bit monetary amounts. Preserve their
// decimal representation; Paystack transaction IDs can exceed the SQL int range.
export function providerId(value: unknown, label: string): string {
  if (typeof value === 'number' && (!Number.isSafeInteger(value) || value <= 0)) throw new Error(`Invalid ${label}`);
  if (typeof value !== 'number' && typeof value !== 'string') throw new Error(`Invalid ${label}`);
  const id = String(value);
  if (!/^[1-9][0-9]{0,19}$/.test(id)) throw new Error(`Invalid ${label}`);
  return id;
}

// Stripe retains two-decimal API amounts for UGX/ISK, but prohibits fractions.
const zeroDecimal = new Set(['BIF', 'CLP', 'DJF', 'GNF', 'JPY', 'KMF', 'KRW', 'MGA', 'PYG', 'RWF', 'VND', 'VUV', 'XAF', 'XOF', 'XPF']);
export function priceMinor(price: unknown, currency: string): number {
  if (!/^[A-Z]{3}$/.test(currency)) throw new Error('Invalid currency');
  const value = Number(price);
  if (['UGX', 'ISK'].includes(currency) && !Number.isInteger(value)) throw new Error('Invalid coin package price');
  const scaled = value * (zeroDecimal.has(currency) ? 1 : 100);
  if (!Number.isFinite(value) || value <= 0 || Math.abs(scaled - Math.round(scaled)) > 0.00001) {
    throw new Error('Invalid coin package price');
  }
  return positiveInteger(Math.round(scaled), 'coin package price');
}

export function mobileMoneyPrice(country: string, row: { currency: unknown; price: unknown } | null): number {
  if (country !== 'GH') throw new Error('Mobile money is available for Ghana GHS prices only');
  if (!row || String(row.currency).toUpperCase() !== 'GHS') {
    throw new Error('A Ghana GHS package price is not configured');
  }
  const amount = priceMinor(row.price, 'GHS');
  if (amount < 100) throw new Error('Amount is below the minimum charge');
  return amount;
}

export function assertPaidCharge(
  charge: { reference?: unknown; amount?: unknown; currency?: unknown; status?: unknown },
  purchase: { session_id: string; amount_cents: number; currency: string },
) {
  if (charge.status !== 'success' || charge.reference !== purchase.session_id ||
      positiveInteger(charge.amount, 'charge amount') !== purchase.amount_cents ||
      String(charge.currency).toUpperCase() !== purchase.currency) {
    throw new Error('The verified charge does not match the purchase');
  }
}

export async function hmacSha512Hex(payload: string, secret: string): Promise<string> {
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-512' }, false, ['sign']);
  const sig = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(payload));
  return [...new Uint8Array(sig)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

function constantTimeEqual(a: string, b: string) {
  if (!/^[a-f0-9]{128}$/.test(a) || !/^[a-f0-9]{128}$/.test(b)) return false;
  let difference = 0;
  for (let i = 0; i < a.length; i++) difference |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return difference === 0;
}

export async function verifyPaystackSignature(
  payload: string, headers: Headers, apiSecret: string, signingSecret: string,
  now = Math.floor(Date.now() / 1000),
): Promise<boolean> {
  const header = headers.get('paystack-signature');
  if (header !== null) {
    if (!signingSecret) return false;
    let timestamp: number | undefined;
    const signatures: string[] = [];
    for (const part of header.split(',')) {
      const index = part.indexOf('=');
      if (index < 0) continue;
      const key = part.slice(0, index).trim();
      const value = part.slice(index + 1).trim();
      if (key === 't') {
        if (timestamp !== undefined || !/^\d+$/.test(value)) return false;
        timestamp = Number(value);
      } else if (key === 'v1') {
        const colon = value.indexOf(':');
        if (colon > 0 && value.startsWith('whk_')) signatures.push(value.slice(colon + 1));
      }
    }
    if (!Number.isSafeInteger(timestamp) || Math.abs(now - timestamp!) > 300) return false;
    const digest = await hmacSha512Hex(`${timestamp}.${payload}`, signingSecret);
    return signatures.some((signature) => constantTimeEqual(digest, signature));
  }
  // Legacy headers use the API secret. Once a dedicated signing secret is
  // configured, require the timestamped header to prevent downgrade/replay.
  if (signingSecret || !apiSecret) return false;
  return constantTimeEqual(await hmacSha512Hex(payload, apiSecret), headers.get('x-paystack-signature') ?? '');
}
