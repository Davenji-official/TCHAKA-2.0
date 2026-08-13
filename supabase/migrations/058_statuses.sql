-- ============================================================
-- TCHAKA 2.0
-- Migration 058
-- 24h statuses ("stories") — personal or scoped to a project's
-- workspace, with views and likes.
-- ============================================================


-- ============================================================
-- 1. STORAGE BUCKET
-- Public, like avatars — a status is meant to be seen instantly
-- without a signed-URL round trip. Size limit covers short video
-- clips (50 MB) as well as photos.
-- ============================================================

insert into storage.buckets (
    id,
    name,
    public,
    file_size_limit,
    allowed_mime_types
)
values (
    'status-media',
    'status-media',
    true,
    52428800,
    array[
        'image/jpeg',
        'image/png',
        'image/webp',
        'video/mp4',
        'video/quicktime'
    ]
)
on conflict (id) do update
set
    public = true,
    file_size_limit = 52428800,
    allowed_mime_types = array[
        'image/jpeg',
        'image/png',
        'image/webp',
        'video/mp4',
        'video/quicktime'
    ];


-- ============================================================
-- STORAGE PATH
--
-- status-media/
--   {author_id}/
--     {timestamp}.{ext}
--
-- Every upload gets its own filename (unlike avatars), so a
-- user's past statuses keep working even after they post a new
-- one — cleanup happens separately, by expiry, not by overwrite.
-- ============================================================

drop policy if exists "status_media_storage_insert"
on storage.objects;

create policy "status_media_storage_insert"
on storage.objects
for insert
to authenticated
with check (
    bucket_id = 'status-media'
    and split_part(name, '/', 1) = (select auth.uid())::text
);

drop policy if exists "status_media_storage_delete"
on storage.objects;

create policy "status_media_storage_delete"
on storage.objects
for delete
to authenticated
using (
    bucket_id = 'status-media'
    and split_part(name, '/', 1) = (select auth.uid())::text
);

drop policy if exists "status_media_storage_select_public"
on storage.objects;

create policy "status_media_storage_select_public"
on storage.objects
for select
to public
using (
    bucket_id = 'status-media'
);


-- ============================================================
-- 2. TABLES
-- ============================================================

create table if not exists public.statuses (
    id uuid primary key default gen_random_uuid(),

    author_id uuid not null
        references public.profiles(id)
        on delete cascade,

    -- Null = personal status shown in the global stories bar.
    -- Set  = workspace status, visible only inside that project's
    --        collaboration space, as asked for explicitly.
    project_id uuid
        references public.projects(id)
        on delete cascade,

    media_url text not null,
    media_type text not null,
    caption text,

    created_at timestamptz not null default now(),
    expires_at timestamptz not null default (now() + interval '24 hours'),

    constraint statuses_media_type_check
        check (media_type in ('image', 'video')),

    constraint statuses_caption_length
        check (caption is null or char_length(caption) <= 500)
);

create index if not exists statuses_author_expiry_idx
    on public.statuses (author_id, expires_at);

create index if not exists statuses_project_expiry_idx
    on public.statuses (project_id, expires_at)
    where project_id is not null;


create table if not exists public.status_views (
    status_id uuid not null
        references public.statuses(id)
        on delete cascade,

    viewer_id uuid not null
        references public.profiles(id)
        on delete cascade,

    viewed_at timestamptz not null default now(),

    primary key (status_id, viewer_id)
);


create table if not exists public.status_likes (
    status_id uuid not null
        references public.statuses(id)
        on delete cascade,

    profile_id uuid not null
        references public.profiles(id)
        on delete cascade,

    created_at timestamptz not null default now(),

    primary key (status_id, profile_id)
);


-- ============================================================
-- 3. RLS — STATUSES
-- Personal statuses are visible to any authenticated user (TCHAKA
-- is an open discovery network, same as profiles/projects already
-- are). Project statuses are visible only to that project's active
-- members/creator, same rule as channels and tasks.
-- ============================================================

alter table public.statuses enable row level security;

create policy "statuses_select_personal"
on public.statuses
for select
to authenticated
using (
    project_id is null
);

create policy "statuses_select_project_member"
on public.statuses
for select
to authenticated
using (
    project_id is not null
    and (
        exists (
            select 1
            from public.project_members pm
            where pm.project_id = statuses.project_id
              and pm.profile_id = (select auth.uid())
              and pm.status = 'active'
        )
        or exists (
            select 1
            from public.projects p
            where p.id = statuses.project_id
              and p.creator_id = (select auth.uid())
        )
    )
);

create policy "statuses_insert_own"
on public.statuses
for insert
to authenticated
with check (
    author_id = (select auth.uid())
    and (
        project_id is null
        or exists (
            select 1
            from public.project_members pm
            where pm.project_id = statuses.project_id
              and pm.profile_id = (select auth.uid())
              and pm.status = 'active'
        )
        or exists (
            select 1
            from public.projects p
            where p.id = statuses.project_id
              and p.creator_id = (select auth.uid())
        )
    )
);

create policy "statuses_delete_own_or_project_admin"
on public.statuses
for delete
to authenticated
using (
    author_id = (select auth.uid())
    or (
        project_id is not null
        and exists (
            select 1
            from public.project_members pm
            where pm.project_id = statuses.project_id
              and pm.profile_id = (select auth.uid())
              and pm.status = 'active'
              and pm.role in ('owner', 'admin')
        )
    )
);


-- ============================================================
-- 4. RLS — VIEWS
-- ============================================================

alter table public.status_views enable row level security;

create policy "status_views_select_own_or_author"
on public.status_views
for select
to authenticated
using (
    viewer_id = (select auth.uid())
    or exists (
        select 1
        from public.statuses s
        where s.id = status_views.status_id
          and s.author_id = (select auth.uid())
    )
);

create policy "status_views_insert_own"
on public.status_views
for insert
to authenticated
with check (
    viewer_id = (select auth.uid())
);


-- ============================================================
-- 5. RLS — LIKES
-- ============================================================

alter table public.status_likes enable row level security;

create policy "status_likes_select_authenticated"
on public.status_likes
for select
to authenticated
using (true);

create policy "status_likes_insert_own"
on public.status_likes
for insert
to authenticated
with check (
    profile_id = (select auth.uid())
);

create policy "status_likes_delete_own"
on public.status_likes
for delete
to authenticated
using (
    profile_id = (select auth.uid())
);


-- ============================================================
-- 6. NOTIFICATIONS — LIKE ON STATUS
-- Mirrors the existing like/comment notification pattern.
-- ============================================================

create or replace function public.notify_status_like()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_author_id uuid;
    v_liker_name text;
begin
    select s.author_id
    into v_author_id
    from public.statuses s
    where s.id = new.status_id;

    if v_author_id is null or v_author_id = new.profile_id then
        return new;
    end if;

    select coalesce(
        nullif(p.full_name, ''),
        nullif(p.username, ''),
        'Un utilisateur'
    )
    into v_liker_name
    from public.profiles p
    where p.id = new.profile_id;

    insert into public.notifications (
        recipient_id,
        actor_id,
        type,
        title,
        body,
        entity_type,
        entity_id
    )
    values (
        v_author_id,
        new.profile_id,
        'like',
        v_liker_name,
        'A aimé votre statut.',
        'status',
        new.status_id
    );

    return new;
end;
$$;

drop trigger if exists status_like_notification
on public.status_likes;

create trigger status_like_notification
after insert on public.status_likes
for each row
execute function public.notify_status_like();


-- ============================================================
-- 7. REALTIME
-- ============================================================

do $$
begin
    if not exists (
        select 1
        from pg_publication_tables
        where pubname = 'supabase_realtime'
          and schemaname = 'public'
          and tablename = 'statuses'
    ) then
        alter publication supabase_realtime add table public.statuses;
    end if;
end $$;


-- ============================================================
-- END OF MIGRATION 058
-- ============================================================
