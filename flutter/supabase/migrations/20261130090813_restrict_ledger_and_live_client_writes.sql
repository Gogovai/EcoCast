-- Accounting and message moderation each have dedicated server-side functions.
REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER
  ON public.platform_revenue, public.wallet_transactions, public.live_room_messages
  FROM PUBLIC, anon, authenticated;

-- A creator can manage tier details. Membership RPCs maintain member_count.
REVOKE INSERT, UPDATE ON public.fan_club_tiers FROM PUBLIC, anon, authenticated;
GRANT INSERT (creator_id, name, description, price_coins_monthly, price_coins_yearly,
              perks, badge_color, is_active)
  ON public.fan_club_tiers TO authenticated;
GRANT UPDATE (name, description, price_coins_monthly, price_coins_yearly,
              perks, badge_color, is_active, updated_at)
  ON public.fan_club_tiers TO authenticated;

-- The host pin RPC executes with caller privileges. Its trigger checks the host.
GRANT UPDATE ("IsPinned") ON public.live_room_messages TO authenticated;
