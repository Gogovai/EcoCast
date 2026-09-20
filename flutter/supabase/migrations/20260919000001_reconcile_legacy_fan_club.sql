-- ═════════════════════════════════════════════════════════════════════
-- Reconcile the superseded fan-club tables (Podbean 2025 §14 / §36)
--
-- `20260907000000_podbean_feature_parity.sql` shipped a FIRST-DRAFT fan
-- club: `fan_clubs` (one per creator, `tiers` as jsonb) plus
-- `fan_club_members` keyed by `club_id` with a plain-text `tier`.
--
-- The shipping design is `20260920000004_add_fan_club.sql`:
--   fan_club_tiers (uuid) → fan_club_members (uuid, tier_id, status,
--   expires_at) → fan_club_posts.
--
-- Because that migration uses `CREATE TABLE IF NOT EXISTS`, the existing
-- `fan_club_members` would silently survive with the OLD shape and the next
-- statement (`CREATE INDEX ... (tier_id)`) would fail with
-- "column tier_id does not exist" — aborting the whole migration.
--
-- Fix: move the draft tables out of the way under a `legacy_` prefix. This
-- is a RENAME, not a DROP, so any rows are preserved for audit and the
-- names are free for the new design. Nothing else in the schema references
-- either table (verified across every migration).
--
-- Idempotent: safe to run repeatedly.
-- ═════════════════════════════════════════════════════════════════════

DO $$
BEGIN
  -- 1. The member table: only relocate it while it is still the draft shape
  --    (identified by the absence of the `tier_id` column the new design
  --    requires). Rename it before its parent so the FK follows cleanly.
  IF to_regclass('public.fan_club_members') IS NOT NULL
     AND to_regclass('public.legacy_fan_club_members') IS NULL
     AND NOT EXISTS (
       SELECT 1 FROM information_schema.columns
       WHERE table_schema = 'public'
         AND table_name = 'fan_club_members'
         AND column_name = 'tier_id'
     )
  THEN
    ALTER TABLE public.fan_club_members RENAME TO legacy_fan_club_members;
  END IF;

  -- 2. The club table from the same draft.
  IF to_regclass('public.fan_clubs') IS NOT NULL
     AND to_regclass('public.legacy_fan_clubs') IS NULL
  THEN
    ALTER TABLE public.fan_clubs RENAME TO legacy_fan_clubs;
  END IF;
END $$;

-- Document the relocation in-place so the next reader of the schema knows
-- why these tables exist.
DO $$
BEGIN
  IF to_regclass('public.legacy_fan_club_members') IS NOT NULL THEN
    EXECUTE 'COMMENT ON TABLE public.legacy_fan_club_members IS '
         || quote_literal(
              'Superseded draft fan-club membership (from 20260907000000). '
              || 'Replaced by public.fan_club_members + public.fan_club_tiers. '
              || 'Retained only for audit; not used by the app.'
            );
  END IF;
  IF to_regclass('public.legacy_fan_clubs') IS NOT NULL THEN
    EXECUTE 'COMMENT ON TABLE public.legacy_fan_clubs IS '
         || quote_literal(
              'Superseded draft fan-club record (from 20260907000000). '
              || 'Replaced by public.fan_club_tiers. Retained only for audit.'
            );
  END IF;
END $$;
