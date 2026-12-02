import jpeg from 'npm:jpeg-js@0.4.4';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const reply = (body: unknown, status: number) => Response.json(body, { status, headers: cors });
const limit = 5 * 1024 * 1024;
const client = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
  { auth: { persistSession: false, autoRefreshToken: false } });

Deno.serve(async req => {
  if (req.method === 'OPTIONS') return new Response(null, {headers: cors});
  if (req.method !== 'POST') return reply({error: 'Method not allowed'}, 405);
  const token = req.headers.get('Authorization')?.match(/^Bearer (.+)$/i)?.[1];
  if (!token) return reply({error: 'Sign in to upload'}, 401);
  const {data: {user}, error} = await client.auth.getUser(token);
  if (error || !user) return reply({error: 'Sign in to upload'}, 401);
  if (!req.body || Number(req.headers.get('Content-Length')) > limit) {
    return reply({error: 'Maximum avatar size is 5 MiB'}, 413);
  }

  const chunks: Uint8Array[] = [];
  let size = 0;
  for await (const chunk of req.body) {
    size += chunk.length;
    if (size > limit) return reply({error: 'Maximum avatar size is 5 MiB'}, 413);
    chunks.push(chunk);
  }
  const bytes = new Uint8Array(size);
  let offset = 0;
  for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.length; }

  let clean: Uint8Array;
  try {
    const {width, height, data} = jpeg.decode(bytes, {
      useTArray: true, maxResolutionInMP: 4, maxMemoryUsageInMB: 56, tolerantDecoding: false,
    });
    if (!width || !height) throw new Error('Empty image');
    clean = jpeg.encode({width, height, data}, 86).data;
  } catch {
    return reply({error: 'Choose a valid JPEG profile picture up to 4 megapixels'}, 422);
  }
  const path = user.id + '/' + crypto.randomUUID() + '.jpg';
  const bucket = client.storage.from('avatars');
  const uploaded = await bucket.upload(path, clean, {contentType: 'image/jpeg', upsert: false});
  if (uploaded.error) return reply({error: 'Could not store avatar'}, 503);
  return reply({url: bucket.getPublicUrl(path).data.publicUrl}, 201);
});
