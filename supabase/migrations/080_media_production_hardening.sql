-- TCHAKA 2.0 — Sprint 13
-- Keep the Storage path for statuses so future deletion can clean up
-- the uploaded object without trying to reverse-engineer public URLs.

alter table public.statuses
  add column if not exists media_storage_path text;

create index if not exists statuses_media_storage_path_idx
  on public.statuses (media_storage_path)
  where media_storage_path is not null;

-- Existing statuses are intentionally left untouched: their exact
-- storage path cannot be reconstructed safely in every deployment.
