-- Only upload-avatar can publish new avatar bytes. Service-role writes bypass RLS.
-- Existing images remain readable and owners retain their existing delete policy.
create policy avatar_inserts_require_processor on storage.objects
  as restrictive for insert to anon, authenticated with check (bucket_id <> 'avatars');
create policy avatar_updates_require_processor on storage.objects
  as restrictive for update to anon, authenticated
  using (bucket_id <> 'avatars') with check (bucket_id <> 'avatars');
