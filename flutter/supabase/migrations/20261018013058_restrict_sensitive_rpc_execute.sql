REVOKE ALL ON FUNCTION public.cancel_fan_club_membership(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_fan_club_membership(uuid) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.join_fan_club(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.join_fan_club(uuid) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.send_super_chat(bigint, text, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.send_super_chat(bigint, text, integer) TO authenticated, service_role;

-- These are trigger handlers, not client-callable RPCs.
REVOKE ALL ON FUNCTION public.community_like_counter() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.community_like_counter() TO service_role;

REVOKE ALL ON FUNCTION public.community_reply_counter() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.community_reply_counter() TO service_role;
