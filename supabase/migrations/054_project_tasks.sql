-- ============================================================
-- TCHAKA 2.0
-- Migration 054
-- Project tasks (Kanban board for the collaboration workspace)
-- ============================================================


-- ============================================================
-- 1. TABLE
-- ============================================================

create table if not exists public.project_tasks (
    id uuid primary key default gen_random_uuid(),

    project_id uuid not null
        references public.projects(id)
        on delete cascade,

    title text not null,
    description text,

    status text not null default 'todo',
    priority text not null default 'normal',

    assignee_id uuid
        references public.profiles(id)
        on delete set null,

    due_date date,

    created_by uuid not null
        references public.profiles(id)
        on delete cascade,

    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),

    constraint project_tasks_status_check
        check (
            status in (
                'todo',
                'in_progress',
                'in_review',
                'done'
            )
        ),

    constraint project_tasks_priority_check
        check (
            priority in (
                'low',
                'normal',
                'high',
                'urgent'
            )
        ),

    constraint project_tasks_title_length
        check (char_length(trim(title)) between 1 and 200)
);


-- ============================================================
-- 2. INDEXES
-- ============================================================

create index if not exists project_tasks_project_status_idx
    on public.project_tasks (project_id, status);

create index if not exists project_tasks_assignee_idx
    on public.project_tasks (assignee_id);


-- ============================================================
-- 3. UPDATED_AT TRIGGER
-- ============================================================

create or replace function public.touch_project_task_updated_at()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    new.updated_at = now();
    return new;
end;
$$;

drop trigger if exists project_task_touch_updated_at
on public.project_tasks;

create trigger project_task_touch_updated_at
before update on public.project_tasks
for each row
execute function public.touch_project_task_updated_at();


-- ============================================================
-- 4. RLS
-- Anyone who is an active member of the project, or the project's
-- creator, can see and manage its tasks. Only the task's own creator,
-- the project creator, or a member with an owner/admin role can
-- delete a task.
-- ============================================================

alter table public.project_tasks enable row level security;

create policy "project_tasks_select_members"
on public.project_tasks
for select
to authenticated
using (
    exists (
        select 1
        from public.project_members pm
        where pm.project_id = project_tasks.project_id
          and pm.profile_id = (select auth.uid())
          and pm.status = 'active'
    )
    or exists (
        select 1
        from public.projects p
        where p.id = project_tasks.project_id
          and p.creator_id = (select auth.uid())
    )
);

create policy "project_tasks_insert_members"
on public.project_tasks
for insert
to authenticated
with check (
    created_by = (select auth.uid())
    and (
        exists (
            select 1
            from public.project_members pm
            where pm.project_id = project_tasks.project_id
              and pm.profile_id = (select auth.uid())
              and pm.status = 'active'
        )
        or exists (
            select 1
            from public.projects p
            where p.id = project_tasks.project_id
              and p.creator_id = (select auth.uid())
        )
    )
);

create policy "project_tasks_update_members"
on public.project_tasks
for update
to authenticated
using (
    exists (
        select 1
        from public.project_members pm
        where pm.project_id = project_tasks.project_id
          and pm.profile_id = (select auth.uid())
          and pm.status = 'active'
    )
    or exists (
        select 1
        from public.projects p
        where p.id = project_tasks.project_id
          and p.creator_id = (select auth.uid())
    )
)
with check (
    exists (
        select 1
        from public.project_members pm
        where pm.project_id = project_tasks.project_id
          and pm.profile_id = (select auth.uid())
          and pm.status = 'active'
    )
    or exists (
        select 1
        from public.projects p
        where p.id = project_tasks.project_id
          and p.creator_id = (select auth.uid())
    )
);

create policy "project_tasks_delete_privileged"
on public.project_tasks
for delete
to authenticated
using (
    created_by = (select auth.uid())
    or exists (
        select 1
        from public.projects p
        where p.id = project_tasks.project_id
          and p.creator_id = (select auth.uid())
    )
    or exists (
        select 1
        from public.project_members pm
        where pm.project_id = project_tasks.project_id
          and pm.profile_id = (select auth.uid())
          and pm.status = 'active'
          and pm.role in ('owner', 'admin')
    )
);


-- ============================================================
-- 5. REALTIME
-- So every open Kanban board updates live when a teammate moves or
-- edits a card, the same way messages already do.
-- ============================================================

do $$
begin
    if not exists (
        select 1
        from pg_publication_tables
        where pubname = 'supabase_realtime'
          and schemaname = 'public'
          and tablename = 'project_tasks'
    ) then
        alter publication supabase_realtime add table public.project_tasks;
    end if;
end $$;


-- ============================================================
-- END OF MIGRATION 054
-- ============================================================
