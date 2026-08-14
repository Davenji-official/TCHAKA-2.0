-- ============================================================
-- TCHAKA 2.0
-- Migration 059
-- Workspace file hub — documents, spreadsheets, PDFs, images,
-- short videos shared inside a project's team. Deliberately a
-- separate bucket/table from project-media (migration 044),
-- which is the public cover/gallery image system: this one is
-- private to the team, accepts far more file types, and is
-- gated by active project membership, not public visibility.
-- ============================================================


-- ============================================================
-- 1. BUCKET
-- ============================================================

insert into storage.buckets (
    id,
    name,
    public,
    file_size_limit,
    allowed_mime_types
)
values (
    'project-files',
    'project-files',
    false,
    26214400,
    array[
        'image/jpeg',
        'image/png',
        'image/webp',
        'video/mp4',
        'video/quicktime',
        'application/pdf',
        'application/msword',
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'application/vnd.ms-excel',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'application/vnd.ms-powerpoint',
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
        'text/plain',
        'text/csv',
        'application/zip'
    ]
)
on conflict (id) do update
set
    public = false,
    file_size_limit = 26214400,
    allowed_mime_types = excluded.allowed_mime_types;


-- ============================================================
-- STORAGE PATH: project-files/{project_id}/{uuid}_{filename}
-- ============================================================


-- ============================================================
-- 2. METADATA TABLE
-- The bucket alone can't be listed efficiently or joined to a
-- friendly uploader name — this table is the source of truth
-- for "what files does this project have", the bucket is just
-- where the bytes live.
-- ============================================================

create table if not exists public.project_files (
    id uuid primary key default gen_random_uuid(),

    project_id uuid not null
        references public.projects(id)
        on delete cascade,

    storage_path text not null unique,
    file_name text not null,
    mime_type text,
    file_size_bytes bigint,

    uploaded_by uuid not null
        references public.profiles(id)
        on delete cascade,

    created_at timestamptz not null default now(),

    constraint project_files_name_length
        check (char_length(trim(file_name)) between 1 and 255)
);

create index if not exists project_files_project_idx
    on public.project_files (project_id, created_at desc);


-- ============================================================
-- 3. RLS — TABLE
-- Same access shape as project_tasks (migration 054): active
-- members and the project creator can see and add files;
-- deleting is limited to whoever uploaded it, the creator, or
-- an owner/admin member.
-- ============================================================

alter table public.project_files enable row level security;

create policy "project_files_select_members"
on public.project_files
for select
to authenticated
using (
    exists (
        select 1
        from public.project_members pm
        where pm.project_id = project_files.project_id
          and pm.profile_id = (select auth.uid())
          and pm.status = 'active'
    )
    or exists (
        select 1
        from public.projects p
        where p.id = project_files.project_id
          and p.creator_id = (select auth.uid())
    )
);

create policy "project_files_insert_members"
on public.project_files
for insert
to authenticated
with check (
    uploaded_by = (select auth.uid())
    and (
        exists (
            select 1
            from public.project_members pm
            where pm.project_id = project_files.project_id
              and pm.profile_id = (select auth.uid())
              and pm.status = 'active'
        )
        or exists (
            select 1
            from public.projects p
            where p.id = project_files.project_id
              and p.creator_id = (select auth.uid())
        )
    )
);

create policy "project_files_delete_privileged"
on public.project_files
for delete
to authenticated
using (
    uploaded_by = (select auth.uid())
    or exists (
        select 1
        from public.projects p
        where p.id = project_files.project_id
          and p.creator_id = (select auth.uid())
    )
    or exists (
        select 1
        from public.project_members pm
        where pm.project_id = project_files.project_id
          and pm.profile_id = (select auth.uid())
          and pm.status = 'active'
          and pm.role in ('owner', 'admin')
    )
);


-- ============================================================
-- 4. RLS — STORAGE OBJECTS
-- Mirrors the table policies against the actual file bytes, so
-- knowing a file's URL is never enough on its own — the bucket
-- is private and every read goes through a signed URL that
-- still has to satisfy this policy at generation time.
-- ============================================================

drop policy if exists "project_files_storage_insert"
on storage.objects;

create policy "project_files_storage_insert"
on storage.objects
for insert
to authenticated
with check (
    bucket_id = 'project-files'
    and (
        exists (
            select 1
            from public.project_members pm
            where pm.project_id::text = split_part(name, '/', 1)
              and pm.profile_id = (select auth.uid())
              and pm.status = 'active'
        )
        or exists (
            select 1
            from public.projects p
            where p.id::text = split_part(name, '/', 1)
              and p.creator_id = (select auth.uid())
        )
    )
);

drop policy if exists "project_files_storage_select"
on storage.objects;

create policy "project_files_storage_select"
on storage.objects
for select
to authenticated
using (
    bucket_id = 'project-files'
    and (
        exists (
            select 1
            from public.project_members pm
            where pm.project_id::text = split_part(name, '/', 1)
              and pm.profile_id = (select auth.uid())
              and pm.status = 'active'
        )
        or exists (
            select 1
            from public.projects p
            where p.id::text = split_part(name, '/', 1)
              and p.creator_id = (select auth.uid())
        )
    )
);

drop policy if exists "project_files_storage_delete"
on storage.objects;

create policy "project_files_storage_delete"
on storage.objects
for delete
to authenticated
using (
    bucket_id = 'project-files'
    and (
        exists (
            select 1
            from public.project_members pm
            where pm.project_id::text = split_part(name, '/', 1)
              and pm.profile_id = (select auth.uid())
              and pm.status = 'active'
              and pm.role in ('owner', 'admin')
        )
        or exists (
            select 1
            from public.projects p
            where p.id::text = split_part(name, '/', 1)
              and p.creator_id = (select auth.uid())
        )
        or owner = (select auth.uid())
    )
);


-- ============================================================
-- END OF MIGRATION 059
-- ============================================================
