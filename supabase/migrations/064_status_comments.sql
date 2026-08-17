-- ============================================================
-- TCHAKA 2.0
-- Migration 063
-- Comments on statuses. Visibility piggybacks entirely on the
-- statuses table's own RLS (migration 058): a comment is
-- readable exactly when its status is — personal statuses are
-- open to any authenticated user, project statuses only to
-- active members, matching the existing rule set exactly rather
-- than duplicating it.
-- ============================================================

create table if not exists public.status_comments (
    id uuid primary key default gen_random_uuid(),

    status_id uuid not null
        references public.statuses(id)
        on delete cascade,

    author_id uuid not null
        references public.profiles(id)
        on delete cascade,

    content text not null,

    created_at timestamptz not null default now(),

    constraint status_comments_content_length
        check (char_length(trim(content)) between 1 and 500)
);

create index if not exists status_comments_status_idx
    on public.status_comments (status_id, created_at asc);

alter table public.status_comments enable row level security;

create policy "status_comments_select_if_status_visible"
on public.status_comments
for select
to authenticated
using (
    exists (
        select 1
        from public.statuses s
        where s.id = status_comments.status_id
    )
);

create policy "status_comments_insert_if_status_visible"
on public.status_comments
for insert
to authenticated
with check (
    author_id = (select auth.uid())
    and exists (
        select 1
        from public.statuses s
        where s.id = status_comments.status_id
    )
);

create policy "status_comments_delete_own_or_status_author"
on public.status_comments
for delete
to authenticated
using (
    author_id = (select auth.uid())
    or exists (
        select 1
        from public.statuses s
        where s.id = status_comments.status_id
          and s.author_id = (select auth.uid())
    )
);

do $$
begin
    if not exists (
        select 1
        from pg_publication_tables
        where pubname = 'supabase_realtime'
          and schemaname = 'public'
          and tablename = 'status_comments'
    ) then
        alter publication supabase_realtime
            add table public.status_comments;
    end if;
end $$;

-- Comment notification, matching the pattern already used for
-- status likes in migration 058.
create or replace function public.notify_status_comment()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_status_author uuid;
    v_commenter_name text;
begin
    select author_id into v_status_author
    from public.statuses
    where id = new.status_id;

    if v_status_author is null or v_status_author = new.author_id then
        return new;
    end if;

    select coalesce(nullif(full_name, ''), nullif(username, ''), 'Un utilisateur')
    into v_commenter_name
    from public.profiles
    where id = new.author_id;

    insert into public.notifications (
        recipient_id, actor_id, type, title, body, entity_type, entity_id
    )
    values (
        v_status_author,
        new.author_id,
        'comment',
        v_commenter_name,
        left(new.content, 140),
        'status',
        new.status_id
    );

    return new;
end;
$$;

drop trigger if exists status_comment_notification
on public.status_comments;

create trigger status_comment_notification
after insert on public.status_comments
for each row
execute function public.notify_status_comment();

-- ============================================================
-- END OF MIGRATION 063
-- ============================================================
