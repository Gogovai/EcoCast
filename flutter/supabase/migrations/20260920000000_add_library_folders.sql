-- Library folders for organizing episodes (Podbean parity)

-- ── 1. Folders ────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.library_folders (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  name text NOT NULL,
  icon text NOT NULL DEFAULT 'folder',
  color_hex text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, name)
);

COMMENT ON TABLE public.library_folders IS
  'User-created folders for organizing saved episodes.';

-- ── 2. Folder items (episodes inside a folder) ─────────────────────────
CREATE TABLE IF NOT EXISTS public.library_folder_items (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  folder_id uuid NOT NULL REFERENCES public.library_folders (id) ON DELETE CASCADE,
  episode_id uuid NOT NULL REFERENCES public.episodes ("Id") ON DELETE CASCADE,
  added_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (folder_id, episode_id)
);

-- ── 3. Row-Level Security ───────────────────────────────────────────────
ALTER TABLE public.library_folders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.library_folder_items ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can manage own folders" ON public.library_folders;
CREATE POLICY "Users can manage own folders"
  ON public.library_folders FOR ALL
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can manage own folder items" ON public.library_folder_items;
CREATE POLICY "Users can manage own folder items"
  ON public.library_folder_items FOR ALL
  USING (
    folder_id IN (
      SELECT id FROM public.library_folders WHERE user_id = auth.uid()
    )
  )
  WITH CHECK (
    folder_id IN (
      SELECT id FROM public.library_folders WHERE user_id = auth.uid()
    )
  );

-- ── 4. Indexes ─────────────────────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_library_folders_user_id ON public.library_folders (user_id);
CREATE INDEX IF NOT EXISTS idx_library_folder_items_folder_id ON public.library_folder_items (folder_id);
CREATE INDEX IF NOT EXISTS idx_library_folder_items_episode_id ON public.library_folder_items (episode_id);

-- ─────────────────────────────────────────────────────────────────────
-- Data API grants.
--
-- Post-2026 Supabase projects do NOT auto-expose new tables to the API, so
-- every table needs an explicit GRANT or PostgREST reports
-- `PGRST205: Could not find the table in the schema cache` and the app 404s.
-- RLS still decides which rows are visible at these privilege levels.
-- ─────────────────────────────────────────────────────────────────────
GRANT SELECT, INSERT, UPDATE, DELETE ON public.library_folders TO authenticated;
GRANT ALL ON public.library_folders TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.library_folder_items TO authenticated;
GRANT ALL ON public.library_folder_items TO service_role;
