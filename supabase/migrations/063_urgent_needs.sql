-- ============================================================
-- TCHAKA 2.0
-- Migration 062
-- Urgent needs (mode Urgence) — the table and RPC that
-- lib/features/urgent/{domain,data} already assumed exist, but
-- never had a migration behind them.
-- ============================================================


-- ============================================================
-- 1. TABLE
-- ============================================================

create table if not exists public.urgent_needs (
    id uuid primary key default gen_random_uuid(),

    author_id uuid not null
        references public.profiles(id)
        on delete cascade,

    title text not null,
    description text not null,
    category text not null default 'general',

    severity text not null default 'medium',
    status text not null default 'active',

    location text,
    latitude double precision,
    longitude double precision,

    required_skill_ids text[] not null default '{}',
    resource_types text[] not null default '{}',
    target_types text[] not null default '{}',

    created_at timestamptz not null default now(),
    expires_at timestamptz,
    resolved_at timestamptz,

    constraint urgent_needs_severity_check
        check (severity in ('critical', 'high', 'medium')),

    constraint urgent_needs_status_check
        check (status in ('active', 'mobilizing', 'resolved', 'expired')),

    constraint urgent_needs_title_length
        check (char_length(trim(title)) between 1 and 200),

    constraint urgent_needs_description_length
        check (char_length(trim(description)) between 1 and 3000)
);

create index if not exists urgent_needs_status_idx
    on public.urgent_needs (status, created_at desc);

create index if not exists urgent_needs_author_idx
    on public.urgent_needs (author_id);


-- ============================================================
-- 2. RLS
-- Any signed-in user can see and raise an alert — an urgency is
-- meant to reach as many relevant people as possible, not stay
-- private to a project or a follower list. Only the author can
-- edit or resolve their own alert.
-- ============================================================

alter table public.urgent_needs enable row level security;

create policy "urgent_needs_select_authenticated"
on public.urgent_needs
for select
to authenticated
using (true);

create policy "urgent_needs_insert_own"
on public.urgent_needs
for insert
to authenticated
with check (author_id = (select auth.uid()));

create policy "urgent_needs_update_own"
on public.urgent_needs
for update
to authenticated
using (author_id = (select auth.uid()))
with check (author_id = (select auth.uid()));

create policy "urgent_needs_delete_own"
on public.urgent_needs
for delete
to authenticated
using (author_id = (select auth.uid()));


-- ============================================================
-- 3. EXPIRE OLD URGENCIES
-- Called lazily from the app (urgent_service.dart already does
-- this) rather than on a schedule — no pg_cron set up in this
-- project. Cheap and safe to call as often as the screen loads.
-- ============================================================

create or replace function public.expire_old_urgent_needs()
returns void
language sql
security definer
set search_path = ''
as $$
    update public.urgent_needs
    set status = 'expired'
    where status in ('active', 'mobilizing')
      and expires_at is not null
      and expires_at < now();
$$;

revoke execute
on function public.expire_old_urgent_needs()
from public, anon;

grant execute
on function public.expire_old_urgent_needs()
to authenticated;


-- ============================================================
-- 4. REALTIME
-- ============================================================

do $$
begin
    if not exists (
        select 1
        from pg_publication_tables
        where pubname = 'supabase_realtime'
          and schemaname = 'public'
          and tablename = 'urgent_needs'
    ) then
        alter publication supabase_realtime add table public.urgent_needs;
    end if;
end $$;


-- ============================================================
-- END OF MIGRATION 062
-- ============================================================
