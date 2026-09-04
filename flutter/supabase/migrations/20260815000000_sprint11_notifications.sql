-- ============================================================================
-- EcoCast · Sprint 11: Notifications platform
-- ----------------------------------------------------------------------------
-- Turns the plain `notifications` feed into a production notification system:
--   • richer rows — title, channel (social/podcasts/live/wallet/creator/
--     security/system), deep-link `metadata` jsonb, `is_archived`, `read_at`
--   • `notification_badges` — per-user unread badge count kept fresh by RPCs
--   • client RPCs — mark/archive/restore/delete (single + bulk), search with
--     pagination, unread count, push-token register/unregister
--   • `notify_user` — the ONLY writer (SECURITY DEFINER, service-role only)
--     that respects the recipient's notification preferences (settings)
--   • server-side generation triggers — follows, comments, new episodes,
--     live starts, gifts, withdrawal status, coin top-ups
--   • realtime publication for the notifications table
-- ============================================================================

-- ── 1. Extend notifications ───────────────────────────────────────────────
ALTER TABLE public.notifications
  ADD COLUMN IF NOT EXISTS title text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS channel text NOT NULL DEFAULT 'social'
    CHECK (channel IN ('social', 'podcasts', 'live', 'wallet', 'creator', 'security', 'system')),
  ADD COLUMN IF NOT EXISTS metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS is_archived boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS read_at timestamptz;

CREATE INDEX IF NOT EXISTS idx_notifications_user_created
  ON public.notifications (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_notifications_user_unread
  ON public.notifications (user_id, is_read)
  WHERE is_archived = false;
CREATE INDEX IF NOT EXISTS idx_notifications_user_archived
  ON public.notifications (user_id, is_archived, created_at DESC);

-- ── 2. notification_badges ────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.notification_badges (
  user_id uuid PRIMARY KEY REFERENCES auth.users (id) ON DELETE CASCADE,
  count integer NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_notification_badges_count
  ON public.notification_badges (count);

ALTER TABLE public.notification_badges ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "notification_badges_select_own" ON public.notification_badges;
CREATE POLICY "notification_badges_select_own" ON public.notification_badges
  FOR SELECT TO authenticated USING (user_id = auth.uid());
DROP POLICY IF EXISTS "notification_badges_update_own" ON public.notification_badges;
CREATE POLICY "notification_badges_update_own" ON public.notification_badges
  FOR UPDATE TO authenticated USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

GRANT SELECT ON public.notification_badges TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.notification_badges TO service_role;

-- ── 3. recompute_badge ────────────────────────────────────────────────────
-- Recomputes the unread (non-archived) count for a user. Called at the end of
-- every mutating RPC so the badge never drifts from the feed.
CREATE OR REPLACE FUNCTION public.recompute_badge(p_user_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.notification_badges (user_id, count, updated_at)
  VALUES (
    p_user_id,
    (SELECT count(*) FROM public.notifications
      WHERE user_id = p_user_id AND is_read = false AND is_archived = false),
    now()
  )
  ON CONFLICT (user_id) DO UPDATE SET
    count = (SELECT count(*) FROM public.notifications
      WHERE user_id = p_user_id AND is_read = false AND is_archived = false),
    updated_at = now();
END;
$$;

-- ── 4. notify_user — the single server-side writer ────────────────────────
-- Inserts a notification for the recipient after checking their preference
-- for that notification type (settings table, Sprint 10). The preference
-- column name comes from a hardcoded CASE (never client input), so the
-- dynamic `%I` identifier is injection-safe; the recipient id is bound via
-- a parameter.
CREATE OR REPLACE FUNCTION public.notify_user(
  p_user_id uuid,
  p_type text,
  p_channel text,
  p_title text,
  p_body text,
  p_metadata jsonb DEFAULT '{}'::jsonb,
  p_avatar text DEFAULT NULL
)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_pref_key text;
  v_allowed boolean;
  v_id bigint;
BEGIN
  IF p_user_id IS NULL OR p_type IS NULL OR p_body IS NULL THEN
    RETURN NULL;
  END IF;

  -- Map the notification type to its preference column in `settings`.
  v_pref_key := CASE p_type
    WHEN 'follow'               THEN 'new_follower_alerts'
    WHEN 'like'                 THEN 'comment_alerts'
    WHEN 'comment'              THEN 'comment_alerts'
    WHEN 'reply'                THEN 'reply_alerts'
    WHEN 'mention'              THEN 'mention_alerts'
    WHEN 'newEpisode'           THEN 'new_episode_alerts'
    WHEN 'newPodcast'           THEN 'creator_upload_alerts'
    WHEN 'live'                 THEN 'live_alerts'
    WHEN 'stageInvite'          THEN 'live_alerts'
    WHEN 'stageApproved'        THEN 'live_alerts'
    WHEN 'stageRejected'        THEN 'live_alerts'
    WHEN 'coHost'               THEN 'live_alerts'
    WHEN 'gift'                 THEN 'gift_alerts'
    WHEN 'coins'                THEN 'transaction_alerts'
    WHEN 'withdrawal'           THEN 'withdrawal_alerts'
    WHEN 'withdrawalApproved'   THEN 'withdrawal_alerts'
    WHEN 'withdrawalRejected'   THEN 'withdrawal_alerts'
    WHEN 'paymentFailed'        THEN 'transaction_alerts'
    WHEN 'refund'               THEN 'transaction_alerts'
    WHEN 'verification'         THEN 'verification_alerts'
    WHEN 'verificationRejected' THEN 'verification_alerts'
    WHEN 'milestone'            THEN 'system_announcements'
    WHEN 'trending'             THEN 'creator_upload_alerts'
    WHEN 'passwordChanged'      THEN 'system_announcements'
    WHEN 'emailChanged'         THEN 'system_announcements'
    WHEN 'loginDetected'        THEN 'system_announcements'
    WHEN 'newDevice'            THEN 'system_announcements'
    WHEN 'sessionRevoked'       THEN 'system_announcements'
    WHEN 'twoFactorEnabled'     THEN 'system_announcements'
    WHEN 'system'               THEN 'system_announcements'
    WHEN 'maintenance'          THEN 'system_announcements'
    WHEN 'termsUpdated'         THEN 'system_announcements'
    WHEN 'communityWarning'     THEN 'system_announcements'
    WHEN 'accountNotice'        THEN 'system_announcements'
    ELSE NULL
  END;

  IF v_pref_key IS NOT NULL THEN
    EXECUTE format(
      'SELECT COALESCE((SELECT %I FROM public.settings WHERE user_id = $1), true)',
      v_pref_key
    ) INTO v_allowed USING p_user_id;
    IF NOT v_allowed THEN
      RETURN NULL; -- recipient turned this type off — skip silently
    END IF;
  END IF;

  INSERT INTO public.notifications
    (user_id, type, channel, title, body, avatar, metadata)
  VALUES
    (p_user_id, p_type, p_channel, p_title, p_body, p_avatar, COALESCE(p_metadata, '{}'::jsonb))
  RETURNING id INTO v_id;

  PERFORM public.recompute_badge(p_user_id);
  RETURN v_id;
END;
$$;

REVOKE ALL ON FUNCTION public.notify_user(uuid, text, text, text, text, jsonb, text) FROM public;
GRANT EXECUTE ON FUNCTION public.notify_user(uuid, text, text, text, text, jsonb, text) TO service_role;

-- ── 5. Client RPCs (owner-scoped; grant to authenticated) ────────────────
CREATE OR REPLACE FUNCTION public.get_unread_count()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_count integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.notifications
  WHERE user_id = auth.uid() AND is_read = false AND is_archived = false;
  RETURN v_count;
END;
$$;

CREATE OR REPLACE FUNCTION public.mark_notification_read(p_id bigint)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE public.notifications
  SET is_read = true, read_at = COALESCE(read_at, now())
  WHERE id = p_id AND user_id = auth.uid();
  PERFORM public.recompute_badge(auth.uid());
END;
$$;

CREATE OR REPLACE FUNCTION public.mark_all_notifications_read()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE public.notifications
  SET is_read = true, read_at = COALESCE(read_at, now())
  WHERE user_id = auth.uid() AND is_read = false;
  PERFORM public.recompute_badge(auth.uid());
END;
$$;

CREATE OR REPLACE FUNCTION public.archive_notification(p_id bigint)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE public.notifications
  SET is_archived = true
  WHERE id = p_id AND user_id = auth.uid();
  PERFORM public.recompute_badge(auth.uid());
END;
$$;

CREATE OR REPLACE FUNCTION public.restore_notification(p_id bigint)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE public.notifications
  SET is_archived = false
  WHERE id = p_id AND user_id = auth.uid();
  PERFORM public.recompute_badge(auth.uid());
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_notification(p_id bigint)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  DELETE FROM public.notifications
  WHERE id = p_id AND user_id = auth.uid();
  PERFORM public.recompute_badge(auth.uid());
END;
$$;

-- Batch operation for selection mode: 'read' | 'archive' | 'restore' | 'delete'.
CREATE OR REPLACE FUNCTION public.bulk_notification_action(p_ids bigint[], p_action text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF p_ids IS NULL OR cardinality(p_ids) = 0 THEN
    RETURN;
  END IF;

  IF p_action = 'read' THEN
    UPDATE public.notifications SET is_read = true, read_at = COALESCE(read_at, now())
    WHERE user_id = auth.uid() AND id = ANY (p_ids);
  ELSIF p_action = 'archive' THEN
    UPDATE public.notifications SET is_archived = true
    WHERE user_id = auth.uid() AND id = ANY (p_ids);
  ELSIF p_action = 'restore' THEN
    UPDATE public.notifications SET is_archived = false
    WHERE user_id = auth.uid() AND id = ANY (p_ids);
  ELSIF p_action = 'delete' THEN
    DELETE FROM public.notifications
    WHERE user_id = auth.uid() AND id = ANY (p_ids);
  ELSE
    RAISE EXCEPTION 'Unknown bulk action: %', p_action;
  END IF;

  PERFORM public.recompute_badge(auth.uid());
END;
$$;

-- Search over the owner's notifications with pagination. LIKE wildcards in
-- the raw query are escaped first (same pattern as search_profiles).
CREATE OR REPLACE FUNCTION public.search_notifications(
  p_query text,
  p_limit integer DEFAULT 50,
  p_offset integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_pattern text;
  v_result jsonb;
BEGIN
  IF p_query IS NULL OR btrim(p_query) = '' THEN
    RETURN '[]'::jsonb;
  END IF;

  v_pattern := '%' || replace(replace(replace(
    lower(btrim(p_query)), '\', '\\'), '%', '\%'), '_', '\_') || '%';

  SELECT coalesce(jsonb_agg(row_to_json(t)::jsonb), '[]'::jsonb) INTO v_result
  FROM (
    SELECT id, type, channel, title, body, avatar, is_read, is_archived,
           read_at, metadata, created_at
    FROM public.notifications
    WHERE user_id = auth.uid() AND is_archived = false
      AND (lower(title) LIKE v_pattern OR lower(body) LIKE v_pattern)
    ORDER BY created_at DESC
    LIMIT least(greatest(p_limit, 1), 100) OFFSET greatest(p_offset, 0)
  ) t;

  RETURN v_result;
END;
$$;

-- Recompute the badge from ground truth (client calls after local ops).
CREATE OR REPLACE FUNCTION public.update_badge()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.recompute_badge(auth.uid());
END;
$$;

CREATE OR REPLACE FUNCTION public.register_push_token(
  p_token text,
  p_platform text DEFAULT 'android'
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF p_token IS NULL OR btrim(p_token) = '' THEN
    RETURN;
  END IF;
  INSERT INTO public.push_tokens (user_id, token, platform, updated_at)
  VALUES (auth.uid(), btrim(p_token), p_platform, now())
  ON CONFLICT (user_id, token)
  DO UPDATE SET platform = EXCLUDED.platform, updated_at = now();
END;
$$;

CREATE OR REPLACE FUNCTION public.unregister_push_token(p_token text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  DELETE FROM public.push_tokens
  WHERE token = p_token AND user_id = auth.uid();
END;
$$;

-- Grants: every client RPC is owner-scoped inside the function (auth.uid()),
-- so exposing them to authenticated users cannot leak another user's data.
GRANT EXECUTE ON FUNCTION public.get_unread_count() TO authenticated;
GRANT EXECUTE ON FUNCTION public.mark_notification_read(bigint) TO authenticated;
GRANT EXECUTE ON FUNCTION public.mark_all_notifications_read() TO authenticated;
GRANT EXECUTE ON FUNCTION public.archive_notification(bigint) TO authenticated;
GRANT EXECUTE ON FUNCTION public.restore_notification(bigint) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_notification(bigint) TO authenticated;
GRANT EXECUTE ON FUNCTION public.bulk_notification_action(bigint[], text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.search_notifications(text, integer, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_badge() TO authenticated;
GRANT EXECUTE ON FUNCTION public.register_push_token(text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.unregister_push_token(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.recompute_badge(uuid) TO service_role;

-- ── 6. Server-side generation triggers ───────────────────────────────────
-- Each trigger resolves the recipient's name/avatar and calls notify_user,
-- which is the sole writer and enforces the recipient's preferences.

CREATE OR REPLACE FUNCTION public.fn_notify_on_follow()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_name text;
  v_avatar text;
BEGIN
  IF NEW.follower_id = NEW.following_id THEN
    RETURN NEW;
  END IF;
  SELECT coalesce(full_name, username, 'Someone') INTO v_name
  FROM public.users WHERE id = NEW.follower_id;
  SELECT coalesce(avatar_url, '') INTO v_avatar
  FROM public.users WHERE id = NEW.follower_id;
  BEGIN
    PERFORM public.notify_user(
      NEW.following_id,
      'follow', 'social',
      'New follower',
      v_name || ' started following you',
      jsonb_build_object('user_id', NEW.follower_id::text, 'username', v_name),
      v_avatar
    );
  EXCEPTION WHEN OTHERS THEN
    NULL; -- notifications are best-effort; never break the follow itself
  END;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_notify_on_follow
AFTER INSERT ON public.user_follows
FOR EACH ROW EXECUTE FUNCTION public.fn_notify_on_follow();

CREATE OR REPLACE FUNCTION public.fn_notify_on_comment()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_creator uuid;
  v_name text;
  v_avatar text;
  v_podcast_id text;
  v_body_preview text;
BEGIN
  SELECT p."CreatorId" INTO v_creator
  FROM public.episodes e
  JOIN public.podcasts p ON p."Id" = e."PodcastId"
  WHERE e."Id" = NEW.episode_id;
  IF v_creator IS NULL OR v_creator = NEW.user_id THEN
    RETURN NEW;
  END IF;
  SELECT coalesce(full_name, username, 'Someone'), coalesce(avatar_url, '')
    INTO v_name, v_avatar FROM public.users WHERE id = NEW.user_id;
  v_body_preview := left(replace(NEW.body, E'\n', ' '), 120);
  BEGIN
    PERFORM public.notify_user(
      v_creator,
      'comment', 'social',
      'New comment',
      v_name || ' commented: "' || v_body_preview || '"',
      jsonb_build_object('episode_id', NEW.episode_id::text, 'comment_id', NEW.id::text),
      v_avatar
    );
  EXCEPTION WHEN OTHERS THEN
    NULL; -- never break the comment insert
  END;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_notify_on_comment
AFTER INSERT ON public.comments
FOR EACH ROW EXECUTE FUNCTION public.fn_notify_on_comment();

CREATE OR REPLACE FUNCTION public.fn_notify_on_episode()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_creator uuid;
  v_podcast_title text;
  v_follower uuid;
BEGIN
  IF NOT NEW."IsPublished" THEN
    RETURN NEW;
  END IF;
  SELECT p."CreatorId", p."Title" INTO v_creator, v_podcast_title
  FROM public.podcasts p WHERE p."Id" = NEW."PodcastId";
  IF v_creator IS NULL THEN
    RETURN NEW;
  END IF;

  FOR v_follower IN
    SELECT follower_id FROM public.user_follows
    WHERE following_id = v_creator
    ORDER BY created_at DESC
    LIMIT 500
  LOOP
    BEGIN
      PERFORM public.notify_user(
        v_follower,
        'newEpisode', 'podcasts',
        'New episode',
        v_podcast_title || ' published "' || NEW."Title" || '"',
        jsonb_build_object(
          'episode_id', NEW."Id"::text,
          'podcast_id', coalesce(NEW."PodcastId"::text, '')
        )
      );
    EXCEPTION WHEN OTHERS THEN
      NULL; -- never break the episode publish
    END;
  END LOOP;
  RETURN NEW;
END;
$$;

-- Only the unpublished→published transition may notify. A single
-- AFTER INSERT OR UPDATE trigger cannot reference OLD for INSERTs, so
-- this is split into two: INSERT (row is new, so published means notify)
-- and UPDATE (only the false→true transition; later metadata edits to an
-- already-published episode stay silent).
CREATE TRIGGER trg_notify_on_episode_insert
AFTER INSERT ON public.episodes
FOR EACH ROW
WHEN (NEW."IsPublished" = true)
EXECUTE FUNCTION public.fn_notify_on_episode();

CREATE TRIGGER trg_notify_on_episode
AFTER UPDATE ON public.episodes
FOR EACH ROW
WHEN (NEW."IsPublished" = true AND OLD."IsPublished" IS NOT TRUE)
EXECUTE FUNCTION public.fn_notify_on_episode();

CREATE OR REPLACE FUNCTION public.fn_notify_on_live()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_name text;
  v_avatar text;
  v_follower uuid;
BEGIN
  IF NEW."Status" <> 'live' OR OLD."Status" = 'live' THEN
    RETURN NEW;
  END IF;
  SELECT coalesce(full_name, username, 'A creator'), coalesce(avatar_url, '')
    INTO v_name, v_avatar FROM public.users WHERE id = NEW."HostCreatorId";

  FOR v_follower IN
    SELECT follower_id FROM public.user_follows
    WHERE following_id = NEW."HostCreatorId"
    ORDER BY created_at DESC
    LIMIT 500
  LOOP
    BEGIN
      PERFORM public.notify_user(
        v_follower,
        'live', 'live',
        'Live now',
        v_name || ' is live: "' || NEW."Title" || '"',
        jsonb_build_object('room_id', coalesce(NEW."PublicId"::text, NEW."Id"::text)),
        v_avatar
      );
    EXCEPTION WHEN OTHERS THEN
      NULL; -- never break the live start
    END;
  END LOOP;
  RETURN NEW;
END;
$$;

-- Only the false→true transition may notify: live rooms are updated
-- constantly while live (listener/gift counts, pinned message, locks) and
-- every one of those updates would otherwise re-notify all followers.
CREATE TRIGGER trg_notify_on_live
AFTER UPDATE ON public.live_audio_rooms
FOR EACH ROW
WHEN (NEW."Status" = 'live' AND OLD."Status" IS DISTINCT FROM 'live')
EXECUTE FUNCTION public.fn_notify_on_live();

CREATE OR REPLACE FUNCTION public.fn_notify_on_gift()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_name text;
  v_gift_name text;
BEGIN
  IF NEW."FromUserId" = NEW."CreatorId" THEN
    RETURN NEW;
  END IF;
  SELECT coalesce(full_name, username, 'Someone') INTO v_name
  FROM public.users WHERE id = NEW."FromUserId";
  SELECT coalesce("Name", 'gift') INTO v_gift_name
  FROM public.gift_catalog WHERE "Id" = NEW."GiftId";

  BEGIN
    PERFORM public.notify_user(
      NEW."CreatorId",
      'gift', 'wallet',
      'Gift received',
      v_name || ' sent you a ' || v_gift_name || ' gift',
      jsonb_build_object(
        'room_id', coalesce(NEW."RoomId"::text, ''),
        'amount', NEW."CreatorShare"::text
      )
    );
  EXCEPTION WHEN OTHERS THEN
    NULL; -- never break the gift transaction
  END;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_notify_on_gift
AFTER INSERT ON public.gift_transactions
FOR EACH ROW EXECUTE FUNCTION public.fn_notify_on_gift();

CREATE OR REPLACE FUNCTION public.fn_notify_on_withdrawal()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW."Status" = OLD."Status" THEN
    RETURN NEW;
  END IF;
  BEGIN
    IF NEW."Status" = 'completed' THEN
      PERFORM public.notify_user(
        NEW."CreatorId",
        'withdrawalApproved', 'wallet',
        'Withdrawal approved',
        'Your withdrawal of $' || NEW."Amount"::text || ' has been approved',
        jsonb_build_object('withdrawal_id', NEW."Id"::text)
      );
    ELSIF NEW."Status" = 'rejected' THEN
      PERFORM public.notify_user(
        NEW."CreatorId",
        'withdrawalRejected', 'wallet',
        'Withdrawal rejected',
        'Your withdrawal of $' || NEW."Amount"::text || ' was rejected',
        jsonb_build_object('withdrawal_id', NEW."Id"::text)
      );
    END IF;
  EXCEPTION WHEN OTHERS THEN
    NULL; -- never break the withdrawal status change
  END;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_notify_on_withdrawal
AFTER UPDATE ON public.withdrawals
FOR EACH ROW EXECUTE FUNCTION public.fn_notify_on_withdrawal();

CREATE OR REPLACE FUNCTION public.fn_notify_on_topup()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW."TransactionType" <> 'topUp' THEN
    RETURN NEW;
  END IF;
  BEGIN
    PERFORM public.notify_user(
      NEW."ActorId",
      'coins', 'wallet',
      'Coins purchased',
      'You added ' || NEW."Amount"::text || ' coins to your wallet',
      jsonb_build_object('amount', NEW."Amount"::text)
    );
  EXCEPTION WHEN OTHERS THEN
    NULL; -- never break the wallet top-up
  END;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_notify_on_topup
AFTER INSERT ON public.wallet_transactions
FOR EACH ROW EXECUTE FUNCTION public.fn_notify_on_topup();

-- ── 7. Realtime ─────────────────────────────────────────────────────────
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'notifications'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications;
  END IF;
END;
$$;

-- ── 8. Server-generated only ───────────────────────────────────────────
-- The pre-Sprint-11 RLS policy let any client insert rows into their own
-- feed. Notifications are now written exclusively by notify_user (service
-- role / triggers); drop the client INSERT policy to keep that invariant.
DROP POLICY IF EXISTS "notifications_insert_own" ON public.notifications;
