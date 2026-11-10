-- Minimal disposable PostgreSQL 17 schema matching the live comment columns
-- inspected in production. This validates the pending migration's behavior,
-- not the full historical Supabase migration chain.
DO $$ BEGIN CREATE ROLE anon; EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE ROLE authenticated; EXCEPTION WHEN duplicate_object THEN NULL; END $$;
CREATE SCHEMA auth;
GRANT USAGE ON SCHEMA auth, public TO anon, authenticated;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
 SELECT (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid
$$;
CREATE TABLE public.live_audio_rooms(
 "Id" uuid PRIMARY KEY,"HostCreatorId" uuid NOT NULL,"Status" text DEFAULT 'live',
 "PinnedMessageId" uuid,"UpdatedAt" timestamptz DEFAULT now(),"ChatMode" text DEFAULT 'normal',
 "SlowModeEnabled" boolean DEFAULT false,"SlowModeSeconds" integer DEFAULT 10,"FollowersOnly" boolean DEFAULT false);
CREATE TABLE public.live_room_members("Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 "RoomId" uuid REFERENCES public.live_audio_rooms("Id"),"UserId" uuid,"Role" text DEFAULT 'listener',
 "JoinedAt" timestamptz DEFAULT now(),"LeftAt" timestamptz);
CREATE TABLE public.live_room_messages("Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 "RoomId" uuid REFERENCES public.live_audio_rooms("Id"),"UserId" uuid,"Message" varchar(2000),
 "MessageType" varchar DEFAULT 'chat',"DeletedAt" timestamptz,"CreatedAt" timestamptz DEFAULT now(),
 "UpdatedAt" timestamptz DEFAULT now(),"IsPinned" boolean DEFAULT false,
 "ReplyToId" uuid REFERENCES public.live_room_messages("Id"));
CREATE TABLE public.live_room_bans(room_id uuid,user_id uuid,reason text,created_at timestamptz DEFAULT now(),PRIMARY KEY(room_id,user_id));
CREATE TABLE public.live_room_analytics("RoomId" uuid PRIMARY KEY,"TotalMessages" integer DEFAULT 0,"UpdatedAt" timestamptz DEFAULT now());
CREATE TABLE public.user_follows(follower_id uuid,following_id uuid);
CREATE TABLE public.fan_club_tiers(id uuid PRIMARY KEY,creator_id uuid);
CREATE TABLE public.fan_club_members(id uuid DEFAULT gen_random_uuid(),user_id uuid,tier_id uuid REFERENCES public.fan_club_tiers(id),status text,expires_at timestamptz);
ALTER TABLE public.live_room_messages ENABLE ROW LEVEL SECURITY;
CREATE POLICY messages_select_public ON public.live_room_messages FOR SELECT USING("DeletedAt" IS NULL);
CREATE POLICY messages_update_sender_or_host ON public.live_room_messages FOR UPDATE TO authenticated USING("UserId"=auth.uid());
CREATE POLICY messages_delete_sender_or_host ON public.live_room_messages FOR DELETE TO authenticated USING("UserId"=auth.uid());
-- Model both legacy table grants and explicit column grants. The migration
-- must close both paths even if an old permissive insert policy survives.
CREATE POLICY messages_insert_legacy ON public.live_room_messages FOR INSERT TO authenticated WITH CHECK(true);
GRANT ALL ON public.live_room_messages TO anon,authenticated;
GRANT INSERT("MessageType"),UPDATE("MessageType") ON public.live_room_messages TO authenticated;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO anon,authenticated;
