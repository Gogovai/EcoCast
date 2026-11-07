-- Production migration recovered from recorded Supabase SQL; version 20261105203332.
-- Keep Storage mutations inside the authenticated owner's folder.
ALTER POLICY verification_storage_owner ON storage.objects TO authenticated;
ALTER POLICY audio_update_own ON storage.objects WITH CHECK (bucket_id = 'audio' AND (storage.foldername(name))[1] = (select auth.uid())::text);
ALTER POLICY avatars_update_own ON storage.objects WITH CHECK (bucket_id = 'avatars' AND (storage.foldername(name))[1] = (select auth.uid())::text);
ALTER POLICY banners_update_own ON storage.objects WITH CHECK (bucket_id = 'banners' AND (storage.foldername(name))[1] = (select auth.uid())::text);
ALTER POLICY covers_update_own ON storage.objects WITH CHECK (bucket_id = 'covers' AND (storage.foldername(name))[1] = (select auth.uid())::text);
ALTER POLICY thumbnails_update_own ON storage.objects WITH CHECK (bucket_id = 'thumbnails' AND (storage.foldername(name))[1] = (select auth.uid())::text);
