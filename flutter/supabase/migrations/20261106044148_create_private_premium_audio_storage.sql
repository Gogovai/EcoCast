-- Production migration recovered from recorded Supabase SQL; version 20261106044148.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values ('premium-audio','premium-audio',false,209715200,array['audio/mpeg','audio/mp4','audio/aac','audio/wav','audio/ogg','audio/flac','audio/webm']) on conflict(id) do update set public=false;
create policy premium_audio_insert_own on storage.objects for insert to authenticated with check(bucket_id='premium-audio' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy premium_audio_select_owner on storage.objects for select to authenticated using(bucket_id='premium-audio' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy premium_audio_delete_own on storage.objects for delete to authenticated using(bucket_id='premium-audio' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy premium_audio_update_own on storage.objects for update to authenticated using(bucket_id='premium-audio' and (storage.foldername(name))[1]=(select auth.uid())::text) with check(bucket_id='premium-audio' and (storage.foldername(name))[1]=(select auth.uid())::text);
