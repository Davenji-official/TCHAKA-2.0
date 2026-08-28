-- ============================================================
-- TCHAKA 2.0 — Migration 074
-- Reputation & collaboration reviews: production hardening
-- ============================================================

-- The existing 035/040 migrations created the review table.
-- This migration adds a single server-side entry point and a
-- project-scoped review-target RPC so Flutter never decides
-- whether a review is eligible.

create or replace function public.get_project_review_targets(
    p_project_id uuid
)
returns table (
    profile_id uuid,
    full_name text,
    username text,
    avatar_url text,
    role text,
    my_rating smallint,
    my_comment text
)
language sql
stable
security invoker
set search_path = ''
as $$
    select
        pm.profile_id,
        p.full_name,
        p.username,
        p.avatar_url,
        pm.role,
        cr.rating as my_rating,
        cr.comment as my_comment
    from public.project_members pm
    join public.profiles p
      on p.id = pm.profile_id
    left join public.collaboration_reviews cr
      on cr.project_id = pm.project_id
     and cr.reviewer_id = (select auth.uid())
     and cr.reviewee_id = pm.profile_id
    where pm.project_id = p_project_id
      and pm.status = 'active'
      and pm.profile_id <> (select auth.uid())
      and exists (
          select 1
          from public.projects pr
          where pr.id = p_project_id
            and pr.status = 'completed'
      )
      and exists (
          select 1
          from public.project_members me
          where me.project_id = p_project_id
            and me.profile_id = (select auth.uid())
            and me.status = 'active'
      )
    order by p.full_name nulls last, p.username nulls last;
$$;

revoke execute on function public.get_project_review_targets(uuid)
from public, anon;

grant execute on function public.get_project_review_targets(uuid)
to authenticated;


create or replace function public.submit_collaboration_review(
    p_project_id uuid,
    p_reviewee_id uuid,
    p_rating smallint,
    p_comment text default null
)
returns public.collaboration_reviews
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_reviewer_id uuid := (select auth.uid());
    v_review public.collaboration_reviews;
    v_comment text := nullif(trim(p_comment), '');
begin
    if v_reviewer_id is null then
        raise exception 'AUTH_REQUIRED';
    end if;

    if p_rating < 1 or p_rating > 5 then
        raise exception 'INVALID_RATING';
    end if;

    if p_comment is not null and char_length(trim(p_comment)) > 2000 then
        raise exception 'COMMENT_TOO_LONG';
    end if;

    if v_reviewer_id = p_reviewee_id then
        raise exception 'SELF_REVIEW_NOT_ALLOWED';
    end if;

    if not exists (
        select 1
        from public.projects p
        where p.id = p_project_id
          and p.status = 'completed'
    ) then
        raise exception 'PROJECT_NOT_COMPLETED';
    end if;

    if not exists (
        select 1
        from public.project_members pm
        where pm.project_id = p_project_id
          and pm.profile_id = v_reviewer_id
          and pm.status = 'active'
    ) then
        raise exception 'REVIEWER_NOT_ELIGIBLE';
    end if;

    if not exists (
        select 1
        from public.project_members pm
        where pm.project_id = p_project_id
          and pm.profile_id = p_reviewee_id
          and pm.status = 'active'
    ) then
        raise exception 'REVIEWEE_NOT_ELIGIBLE';
    end if;

    insert into public.collaboration_reviews (
        project_id,
        reviewer_id,
        reviewee_id,
        rating,
        comment
    )
    values (
        p_project_id,
        v_reviewer_id,
        p_reviewee_id,
        p_rating,
        v_comment
    )
    on conflict (project_id, reviewer_id, reviewee_id)
    do update set
        rating = excluded.rating,
        comment = excluded.comment,
        updated_at = now()
    returning * into v_review;

    return v_review;
end;
$$;

revoke execute on function public.submit_collaboration_review(uuid, uuid, smallint, text)
from public, anon;

grant execute on function public.submit_collaboration_review(uuid, uuid, smallint, text)
to authenticated;

-- Keep reputation reads public only through the existing authenticated
-- RPC; no client-side trust score is authoritative.
