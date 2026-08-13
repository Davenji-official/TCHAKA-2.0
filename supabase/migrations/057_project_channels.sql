-- ============================================================
-- TCHAKA 2.0
-- Migration 057
-- Project group discussion channels
--
-- Reuses the existing conversations/messages tables from migration
-- 012 instead of creating a parallel system: a project channel is
-- just a conversations row with type = 'group' and project_id set.
-- Access is granted dynamically to any active project member —
-- unlike direct messages, nobody needs an explicit
-- conversation_members row kept in sync as the team changes.
-- ============================================================


-- ============================================================
-- 1. NEW COLUMNS
-- ============================================================

alter table public.conversations
    add column if not exists project_id uuid
        references public.projects(id)
        on delete cascade;

alter table public.conversations
    add column if not exists channel_key text;

create unique index if not exists conversations_project_channel_key_idx
    on public.conversations (project_id, channel_key)
    where project_id is not null;

create index if not exists conversations_project_id_idx
    on public.conversations (project_id)
    where project_id is not null;


-- ============================================================
-- 2. ADDITIONAL RLS — PROJECT CHANNEL ACCESS
-- These are extra permissive policies alongside the existing
-- migration-012 ones (Postgres OR's every permissive policy for the
-- same command together), so direct messages keep working exactly
-- as before.
-- ============================================================

create policy "conversations_select_project_member"
on public.conversations
for select
to authenticated
using (
    project_id is not null
    and exists (
        select 1
        from public.project_members pm
        where pm.project_id = conversations.project_id
          and pm.profile_id = (select auth.uid())
          and pm.status = 'active'
    )
);

create policy "messages_select_project_channel_member"
on public.messages
for select
to authenticated
using (
    exists (
        select 1
        from public.conversations c
        join public.project_members pm
            on pm.project_id = c.project_id
        where c.id = messages.conversation_id
          and c.project_id is not null
          and pm.profile_id = (select auth.uid())
          and pm.status = 'active'
    )
);

create policy "messages_insert_project_channel_member"
on public.messages
for insert
to authenticated
with check (
    sender_id = (select auth.uid())
    and exists (
        select 1
        from public.conversations c
        join public.project_members pm
            on pm.project_id = c.project_id
        where c.id = messages.conversation_id
          and c.project_id is not null
          and pm.profile_id = (select auth.uid())
          and pm.status = 'active'
    )
);


-- ============================================================
-- 3. GET-OR-CREATE PROJECT CHANNEL
-- Every project effectively always has a "general" channel: the
-- first member to open the workspace's Discussion tab creates it on
-- the fly. Any active member can also create additional named
-- channels (channel_key is a slug the client derives from the title).
-- ============================================================

create or replace function public.get_or_create_project_channel(
    p_project_id uuid,
    p_channel_key text,
    p_title text
)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
    v_me uuid := (select auth.uid());
    v_conversation_id uuid;
    v_is_member boolean;
begin
    if v_me is null then
        raise exception 'Not authenticated';
    end if;

    select exists (
        select 1
        from public.project_members pm
        where pm.project_id = p_project_id
          and pm.profile_id = v_me
          and pm.status = 'active'
    )
    into v_is_member;

    if not v_is_member then
        raise exception 'Not an active member of this project';
    end if;

    select id
    into v_conversation_id
    from public.conversations
    where project_id = p_project_id
      and channel_key = p_channel_key
    limit 1;

    if v_conversation_id is not null then
        return v_conversation_id;
    end if;

    insert into public.conversations (
        type,
        title,
        project_id,
        channel_key,
        created_by
    )
    values (
        'group',
        p_title,
        p_project_id,
        p_channel_key,
        v_me
    )
    returning id into v_conversation_id;

    insert into public.conversation_members (conversation_id, profile_id)
    values (v_conversation_id, v_me)
    on conflict do nothing;

    return v_conversation_id;
end;
$$;

revoke execute
on function public.get_or_create_project_channel(uuid, text, text)
from public, anon;

grant execute
on function public.get_or_create_project_channel(uuid, text, text)
to authenticated;


-- ============================================================
-- 4. LIST PROJECT CHANNELS
-- ============================================================

create or replace function public.list_project_channels(
    p_project_id uuid
)
returns table (
    conversation_id uuid,
    channel_key text,
    title text,
    created_at timestamptz
)
language sql
stable
security invoker
set search_path = ''
as $$
    select
        c.id as conversation_id,
        c.channel_key,
        c.title,
        c.created_at
    from public.conversations c
    where c.project_id = p_project_id
    order by
        case when c.channel_key = 'general' then 0 else 1 end,
        c.created_at asc;
$$;

revoke execute
on function public.list_project_channels(uuid)
from public, anon;

grant execute
on function public.list_project_channels(uuid)
to authenticated;


-- ============================================================
-- END OF MIGRATION 057
-- ============================================================
