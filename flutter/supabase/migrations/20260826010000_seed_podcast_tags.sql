-- ═════════════════════════════════════════════════════════════════════
-- Seed podcast tags → populate `hashtags`
--
-- `hashtags` is computed from podcast/episode `Tags` arrays, but the
-- seed migration never set Tags — so the table was empty and the Discover
-- trend chips fell back to hard-coded labels. Tag the seeded catalog and
-- recompute so the chips are real backend data.
--
-- Idempotent: only tags rows whose Tags array is still empty.
-- ═════════════════════════════════════════════════════════════════════

UPDATE public.podcasts
SET "Tags" = CASE "Title"
  WHEN 'The Future of AI'  THEN ARRAY['AIRevolution', 'Tech']
  WHEN 'Mindful Mornings'  THEN ARRAY['MindfulLiving', 'Wellness']
  WHEN 'Startup Stories'   THEN ARRAY['StartupLife', 'Founders']
  WHEN 'Deep Space Lore'   THEN ARRAY['SpaceExploration', 'Science']
  WHEN 'Stand-Up Hour'     THEN ARRAY['ComedyGold', 'Humor']
  WHEN 'Finance Unlocked'  THEN ARRAY['FinanceTips', 'Investing']
  ELSE "Tags"
END
WHERE "Status" = 'published'
  AND "Tags" IS NULL OR array_length("Tags", 1) IS NULL;

-- Rebuild the hashtag aggregates from the now-tagged catalog. Also covers
-- episode tags via the same function (episodes are seeded too).
SELECT public.refresh_hashtags();
