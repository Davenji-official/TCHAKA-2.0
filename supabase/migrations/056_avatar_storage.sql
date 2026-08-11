-- ============================================================
-- TCHAKA 2.0
-- Migration 056
-- Avatar storage bucket (profile photos taken from camera/gallery)
-- ============================================================

insert into storage.buckets (
    id,
    name,
    public,
    file_size_limit,
    allowed_mime_types
)
values (
    'avatars',
    'avatars',
    true,
    5242880,
    array[
        'image/jpeg',
        'image/png',
        'image/webp'
    ]
)
on conflict (id) do update
set
    public = true,
    file_size_limit = 5242880,
    allowed_mime_types = array[
        'image/jpeg',
        'image/png',
        'image/webp'
    ];


-- ============================================================
-- STORAGE PATH
--
-- avatars/
--   {user_id}/
--     avatar.jpg
--
-- One current avatar per user — the app always uploads to the
-- same filename so re-uploading simply replaces the old photo
-- (upsert) instead of accumulating orphaned files.
-- ============================================================


-- ============================================================
-- INSERT / UPDATE — only your own folder
-- ============================================================

drop policy if exists "avatars_storage_insert"
on storage.objects;

create policy "avatars_storage_insert"
on storage.objects
for insert
to authenticated
with check (
    bucket_id = 'avatars'
    and split_part(name, '/', 1) = (select auth.uid())::text
);

drop policy if exists "avatars_storage_update"
on storage.objects;

create policy "avatars_storage_update"
on storage.objects
for update
to authenticated
using (
    bucket_id = 'avatars'
    and split_part(name, '/', 1) = (select auth.uid())::text
)
with check (
    bucket_id = 'avatars'
    and split_part(name, '/', 1) = (select auth.uid())::text
);


-- ============================================================
-- DELETE — only your own folder
-- ============================================================

drop policy if exists "avatars_storage_delete"
on storage.objects;

create policy "avatars_storage_delete"
on storage.objects
for delete
to authenticated
using (
    bucket_id = 'avatars'
    and split_part(name, '/', 1) = (select auth.uid())::text
);


-- ============================================================
-- SELECT — public bucket, anyone can view any avatar
-- ============================================================

drop policy if exists "avatars_storage_select_public"
on storage.objects;

create policy "avatars_storage_select_public"
on storage.objects
for select
to public
using (
    bucket_id = 'avatars'
);


-- ============================================================
-- END OF MIGRATION 056
-- ============================================================
