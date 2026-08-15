-- ============================================================
-- TCHAKA 2.0
-- Migration 060
-- Fine-grained workspace permissions (Owner/Admin/Editor/
-- Member/Viewer), separate from project_members.role.
--
-- role (existing, migration 013) describes WHAT someone does on
-- the project — Founder, Designer, Agronomist, whatever the team
-- picks. permission_level (new) describes WHAT THEY'RE ALLOWED
-- TO DO in the workspace. A "Marketing" role can be an Editor;
-- an outside advisor can hold the "Data Analyst" role and still
-- only be a Viewer. The two are independent on purpose.
-- ============================================================


-- ============================================================
-- 1. COLUMN
-- ============================================================

alter table public.project_members
    add column if not exists permission_level text not null default 'member';

do $$
begin
    if not exists (
        select 1
        from pg_constraint
        where conname = 'project_members_permission_level_check'
    ) then
        alter table public.project_members
            add constraint project_members_permission_level_check
            check (
                permission_level in (
                    'owner',
                    'admin',
                    'editor',
                    'member',
                    'viewer'
                )
            );
    end if;
end $$;

-- Backfill: whoever already holds the functional 'owner' role
-- starts out with owner-level permissions too. Everyone else
-- keeps the safe 'member' default this column already has.
update public.project_members
set permission_level = 'owner'
where role = 'owner'
  and permission_level = 'member';


-- ============================================================
-- 2. CHANGE A MEMBER'S PERMISSION LEVEL
-- Only an owner/admin (by permission_level) or the project
-- creator can change someone's level. Always leaves at least
-- one owner standing, so a project can never lock itself out.
-- ============================================================

create or replace function public.set_project_member_permission(
    p_project_id uuid,
    p_member_profile_id uuid,
    p_permission_level text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_uid uuid := (select auth.uid());
    v_caller_level text;
    v_is_creator boolean;
begin
    if v_uid is null then
        raise exception 'Authentication required';
    end if;

    if p_permission_level not in (
        'owner', 'admin', 'editor', 'member', 'viewer'
    ) then
        raise exception 'Invalid permission level: %', p_permission_level;
    end if;

    select exists (
        select 1
        from public.projects p
        where p.id = p_project_id
          and p.creator_id = v_uid
    )
    into v_is_creator;

    select pm.permission_level
    into v_caller_level
    from public.project_members pm
    where pm.project_id = p_project_id
      and pm.profile_id = v_uid
      and pm.status = 'active';

    if not v_is_creator
       and coalesce(v_caller_level, '') not in ('owner', 'admin') then
        raise exception
            'Only an owner or admin can change workspace permissions';
    end if;

    if p_permission_level <> 'owner' then
        if (
            select count(*)
            from public.project_members pm2
            where pm2.project_id = p_project_id
              and pm2.permission_level = 'owner'
              and pm2.status = 'active'
        ) <= 1
        and exists (
            select 1
            from public.project_members pm3
            where pm3.project_id = p_project_id
              and pm3.profile_id = p_member_profile_id
              and pm3.permission_level = 'owner'
        ) then
            raise exception
                'A project must always keep at least one owner';
        end if;
    end if;

    update public.project_members
    set permission_level = p_permission_level
    where project_id = p_project_id
      and profile_id = p_member_profile_id;
end;
$$;

revoke execute
on function public.set_project_member_permission(uuid, uuid, text)
from public, anon;

grant execute
on function public.set_project_member_permission(uuid, uuid, text)
to authenticated;


-- ============================================================
-- 3. ENFORCE ON TASKS AND FILES
-- Everyone active can still read (a Viewer can see everything).
-- Creating/uploading now needs Editor level or above. Delete
-- policies already existed (migrations 054/059) — extended with
-- an OR on permission_level rather than replaced, so nothing
-- that already worked stops working.
-- ============================================================

drop policy if exists "project_tasks_insert_members"
on public.project_tasks;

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
              and pm.permission_level in ('owner', 'admin', 'editor')
        )
        or exists (
            select 1
            from public.projects p
            where p.id = project_tasks.project_id
              and p.creator_id = (select auth.uid())
        )
    )
);

drop policy if exists "project_tasks_delete_privileged"
on public.project_tasks;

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
          and (
              pm.role in ('owner', 'admin')
              or pm.permission_level in ('owner', 'admin')
          )
    )
);

drop policy if exists "project_files_insert_members"
on public.project_files;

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
              and pm.permission_level in ('owner', 'admin', 'editor')
        )
        or exists (
            select 1
            from public.projects p
            where p.id = project_files.project_id
              and p.creator_id = (select auth.uid())
        )
    )
);

drop policy if exists "project_files_delete_privileged"
on public.project_files;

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
          and (
              pm.role in ('owner', 'admin')
              or pm.permission_level in ('owner', 'admin')
          )
    )
);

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
              and pm.permission_level in ('owner', 'admin', 'editor')
        )
        or exists (
            select 1
            from public.projects p
            where p.id::text = split_part(name, '/', 1)
              and p.creator_id = (select auth.uid())
        )
    )
);


-- ============================================================
-- 4. EXPOSE permission_level ON THE MEMBER LIST RPC
-- get_project_members (migration 051) predates this column, and
-- Postgres won't let create-or-replace change a function's
-- RETURNS TABLE shape — drop first, then recreate with the
-- extra column.
-- ============================================================

drop function if exists public.get_project_members(uuid);

create or replace function public.get_project_members(
    p_project_id uuid
)
returns table (
    profile_id uuid,
    role text,
    permission_level text,
    status text,
    joined_at timestamptz,
    username text,
    full_name text,
    avatar_url text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_uid uuid := (select auth.uid());
begin
    if v_uid is null then
        raise exception 'Authentication required';
    end if;

    if not exists (
        select 1
        from public.projects p
        where p.id = p_project_id
          and p.visibility <> 'private'
          and p.status <> 'archived'
    )
    and not exists (
        select 1
        from public.project_members pm
        where pm.project_id = p_project_id
          and pm.profile_id = v_uid
          and pm.status = 'active'
    ) then
        raise exception 'Project collaboration access denied';
    end if;

    return query
    select
        pm.profile_id,
        pm.role,
        pm.permission_level,
        pm.status,
        pm.joined_at,
        pp.username,
        pp.full_name,
        pp.avatar_url
    from public.project_members pm
    left join public.public_profiles pp
        on pp.id = pm.profile_id
    where pm.project_id = p_project_id
      and pm.status = 'active'
    order by pm.joined_at asc nulls last;
end;
$$;

revoke all on function public.get_project_members(uuid) from public;
grant execute on function public.get_project_members(uuid) to authenticated;


-- ============================================================
-- END OF MIGRATION 060
-- ============================================================
