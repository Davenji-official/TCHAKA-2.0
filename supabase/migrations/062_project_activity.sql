-- ============================================================
-- TCHAKA 2.0
-- Migration 062
-- Workspace activity journal — an immutable timeline of what
-- happened on a project ("Dave a ajouté Sarah", "Jean a terminé
-- une tâche"...), as described in the original TCHAKA workspace
-- vision. Entries are written by the app right after an action
-- succeeds (not by database triggers) — simpler, and each
-- feature can log exactly what it knows in plain language
-- instead of a trigger guessing from raw row changes.
-- ============================================================

create table if not exists public.project_activity (
    id uuid primary key default gen_random_uuid(),

    project_id uuid not null
        references public.projects(id)
        on delete cascade,

    actor_id uuid
        references public.profiles(id)
        on delete set null,

    action_type text not null,
    description text not null,

    created_at timestamptz not null default now(),

    constraint project_activity_description_length
        check (char_length(trim(description)) between 1 and 500)
);

create index if not exists project_activity_project_idx
    on public.project_activity (project_id, created_at desc);

alter table public.project_activity enable row level security;

create policy "project_activity_select_members"
on public.project_activity
for select
to authenticated
using (
    exists (
        select 1
        from public.project_members pm
        where pm.project_id = project_activity.project_id
          and pm.profile_id = (select auth.uid())
          and pm.status = 'active'
    )
    or exists (
        select 1
        from public.projects p
        where p.id = project_activity.project_id
          and p.creator_id = (select auth.uid())
    )
);

create policy "project_activity_insert_members"
on public.project_activity
for insert
to authenticated
with check (
    actor_id = (select auth.uid())
    and (
        exists (
            select 1
            from public.project_members pm
            where pm.project_id = project_activity.project_id
              and pm.profile_id = (select auth.uid())
              and pm.status = 'active'
        )
        or exists (
            select 1
            from public.projects p
            where p.id = project_activity.project_id
              and p.creator_id = (select auth.uid())
        )
    )
);

do $$
begin
    if not exists (
        select 1
        from pg_publication_tables
        where pubname = 'supabase_realtime'
          and schemaname = 'public'
          and tablename = 'project_activity'
    ) then
        alter publication supabase_realtime add table public.project_activity;
    end if;
end $$;

-- ============================================================
-- END OF MIGRATION 062
-- ============================================================
