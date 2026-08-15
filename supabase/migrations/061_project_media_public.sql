-- ============================================================
-- TCHAKA 2.0
-- Migration 061
-- Make project-media public.
--
-- These are cover/gallery images for projects that are already
-- shown publicly on project cards throughout the app (Feed,
-- Explore, recommendations) — a private bucket needing signed
-- URLs never matched what this bucket is actually used for.
-- Privacy for a project is controlled by projects.visibility /
-- projects.status, not by hiding the image bytes. Avatars
-- (migration 056) are already public for the same reason.
-- ============================================================

update storage.buckets
set public = true
where id = 'project-media';

-- ============================================================
-- END OF MIGRATION 061
-- ============================================================
