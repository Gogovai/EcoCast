-- Live host RPC hardening.
-- These functions are SECURITY DEFINER and must never be callable by anonymous users.
revoke execute on function public.disconnect_speaker(uuid, uuid) from public;
revoke execute on function public.mute_speaker(uuid, uuid, boolean) from public;
revoke execute on function public.set_live_room_greeting(uuid, text) from public;
