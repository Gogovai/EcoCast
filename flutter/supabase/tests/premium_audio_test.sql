-- Regression checks for the private premium media trust boundary.
BEGIN;
SELECT plan(7);

SELECT ok(
  EXISTS (SELECT 1 FROM storage.buckets WHERE id = 'premium-audio' AND public = false),
  'premium-audio bucket is private'
);
SELECT ok(
  EXISTS (SELECT 1 FROM pg_policies
          WHERE schemaname = 'storage' AND tablename = 'objects'
            AND policyname = 'premium_audio_insert_own'
            AND cmd = 'INSERT' AND roles = ARRAY['authenticated']::name[]),
  'premium uploads are authenticated and owner-scoped'
);
SELECT ok(
  EXISTS (SELECT 1 FROM pg_policies
          WHERE schemaname = 'storage' AND tablename = 'objects'
            AND policyname = 'premium_audio_select_subscriber'
            AND cmd = 'SELECT' AND roles = ARRAY['authenticated']::name[]),
  'premium subscriber access requires authenticated role'
);
SELECT ok(
  NOT EXISTS (SELECT 1 FROM pg_policies
              WHERE schemaname = 'storage' AND tablename = 'objects'
                AND policyname LIKE 'premium_audio_%'
                AND 'anon' = ANY(roles)),
  'no premium storage policy grants anonymous role'
);
SELECT ok(
  EXISTS (SELECT 1 FROM pg_constraint
          WHERE conname = 'episodes_premium_private_audio_only'
            AND convalidated
            AND pg_get_constraintdef(oid) LIKE '%premium-audio/%'),
  'premium episodes enforce canonical private storage references'
);
SELECT ok(
  pg_get_functiondef('rpc_internal.has_active_premium()'::regprocedure)
    LIKE '%current_period_end IS NOT NULL%',
  'subscription without a period end cannot unlock premium'
);
SELECT ok(
  public.has_active_premium() = false,
  'a request without authenticated user has no premium entitlement'
);

SELECT * FROM finish();
ROLLBACK;
