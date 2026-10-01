-- Keep the episode picker and the audio bucket MIME allowlist in sync.
UPDATE storage.buckets
SET allowed_mime_types = ARRAY[
  'audio/mpeg', 'audio/mp3', 'audio/mp4', 'audio/x-m4a', 'audio/aac',
  'audio/wav', 'audio/x-wav', 'audio/ogg', 'audio/webm', 'video/mp4',
  'audio/flac'
]
WHERE id = 'audio';