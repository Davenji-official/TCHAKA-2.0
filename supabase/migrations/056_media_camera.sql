-- 056_media_camera.sql
-- Extend project_media table to support shorts and camera-captured media

ALTER TABLE IF EXISTS public.project_media
  ADD COLUMN IF NOT EXISTS is_short boolean DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS duration_seconds int,
  ADD COLUMN IF NOT EXISTS thumbnail_url text;

-- Add index on is_short for efficient queries
CREATE INDEX IF NOT EXISTS idx_project_media_is_short ON public.project_media (is_short);
