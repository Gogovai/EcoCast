import { createClient } from "npm:@supabase/supabase-js@2";

// Postgres issues a random one-use job ticket. No user-provided paths are accepted.
Deno.serve(async (req) => {
  const finish = (status: number) => new Response(null, {status});
  if (req.method !== "POST") return finish(405);
  if (!(Number(req.headers.get("content-length")) > 0) ||
      Number(req.headers.get("content-length")) > 100) return finish(400);
  const body = await req.json().catch(() => null);
  if (typeof body?.ticket !== "string" || !/^[0-9a-f-]{36}$/.test(body.ticket)) return finish(400);
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    {auth:{persistSession:false}});
  for (let i=0; i<25; i++) {
    const { data, error } = await admin.rpc("room_music_cleanup_batch", { p_ticket: body.ticket });
    if (error) return finish(503);
    if (!Array.isArray(data)) return finish(404);
    if (!data.length) return finish(204);
    if (data.some((key) => typeof key !== "string" ||
        !/^[a-f0-9-]{36}\/bg-music\/[1-9][0-9]*\/[a-f0-9-]{36}_[0-9]{1,9}_[0-9]{1,2}\.(mp3|m4a|aac|ogg|wav)$/.test(key))) return finish(409);
    const removal = await admin.storage.from("audio").remove(data);
    if (removal.error) return finish(503);
  }
  return finish(503);
});
