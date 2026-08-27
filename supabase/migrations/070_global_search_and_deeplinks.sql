-- TCHAKA 2.0 — Sprint 03
-- Global discovery: people + projects + skills + Shorts.
-- The function is deliberately SECURITY DEFINER so it can read the
-- existing public tables consistently, while privacy/block rules are
-- explicitly enforced in the query.

create or replace function public.global_search(
  p_query text,
  p_type text default 'all',
  p_limit integer default 40
)
returns table (
  result_type text,
  id uuid,
  title text,
  subtitle text,
  image_url text,
  score numeric
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  q text := lower(trim(coalesce(p_query, '')));
  kind text := lower(trim(coalesce(p_type, 'all')));
  lim integer := least(greatest(coalesce(p_limit, 40), 1), 100);
begin
  if (select auth.uid()) is null then
    raise exception 'Utilisateur non authentifié';
  end if;

  if char_length(q) < 2 then
    return;
  end if;

  if kind not in ('all', 'people', 'projects', 'skills', 'shorts') then
    kind := 'all';
  end if;

  return query
  with results as (

    -- PEOPLE
    select
      'person'::text as result_type,
      pp.id,
      coalesce(nullif(pp.full_name, ''), '@' || coalesce(pp.username, 'utilisateur')) as title,
      case
        when pp.username is not null and pp.username <> ''
          then '@' || pp.username
        else coalesce(pp.bio, '')
      end as subtitle,
      pp.avatar_url as image_url,
      (
        case when lower(coalesce(pp.username, '')) = q then 100 else 0 end
        + case when lower(coalesce(pp.full_name, '')) = q then 95 else 0 end
        + case when lower(coalesce(pp.username, '')) like q || '%' then 80 else 0 end
        + case when lower(coalesce(pp.full_name, '')) like q || '%' then 75 else 0 end
        + case when lower(coalesce(pp.full_name, '')) like '%' || q || '%' then 55 else 0 end
        + case when lower(coalesce(pp.bio, '')) like '%' || q || '%' then 15 else 0 end
        + case when pp.is_verified then 5 else 0 end
      )::numeric as score
    from public.public_profiles pp
    where kind in ('all', 'people')
      and (
        lower(coalesce(pp.username, '')) like '%' || q || '%'
        or lower(coalesce(pp.full_name, '')) like '%' || q || '%'
        or lower(coalesce(pp.bio, '')) like '%' || q || '%'
        or exists (
          select 1
          from public.user_skills us
          join public.skills sk on sk.id = us.skill_id
          where us.profile_id = pp.id
            and (
              lower(sk.name) like '%' || q || '%'
              or lower(sk.slug) like '%' || q || '%'
            )
        )
      )

    union all

    -- PROJECTS
    select
      'project'::text,
      p.id,
      p.title,
      coalesce(
        nullif(p.description, ''),
        concat_ws(' • ', p.category, p.city, p.country)
      ),
      p.cover_image_url,
      (
        case when lower(p.title) = q then 100 else 0 end
        + case when lower(p.title) like q || '%' then 80 else 0 end
        + case when lower(p.title) like '%' || q || '%' then 55 else 0 end
        + case when lower(coalesce(p.category, '')) like '%' || q || '%' then 35 else 0 end
        + case when lower(coalesce(p.description, '')) like '%' || q || '%' then 20 else 0 end
        + case when lower(coalesce(p.problem_statement, '')) like '%' || q || '%' then 15 else 0 end
        + case when lower(coalesce(p.solution_description, '')) like '%' || q || '%' then 15 else 0 end
        + case when lower(coalesce(p.city, '')) like '%' || q || '%' then 10 else 0 end
        + case when lower(coalesce(p.country, '')) like '%' || q || '%' then 10 else 0 end
      )::numeric
    from public.projects p
    where kind in ('all', 'projects')
      and p.visibility = 'public'
      and p.status = 'published'
      and not exists (
        select 1
        from public.blocked_users b
        where b.blocker_id = (select auth.uid())
          and b.blocked_id = p.creator_id
      )
      and (
        lower(p.title) like '%' || q || '%'
        or lower(coalesce(p.description, '')) like '%' || q || '%'
        or lower(coalesce(p.problem_statement, '')) like '%' || q || '%'
        or lower(coalesce(p.solution_description, '')) like '%' || q || '%'
        or lower(coalesce(p.category, '')) like '%' || q || '%'
        or lower(coalesce(p.city, '')) like '%' || q || '%'
        or lower(coalesce(p.country, '')) like '%' || q || '%'
        or exists (
          select 1
          from public.project_skills ps
          join public.skills sk on sk.id = ps.skill_id
          where ps.project_id = p.id
            and (
              lower(sk.name) like '%' || q || '%'
              or lower(sk.slug) like '%' || q || '%'
            )
        )
      )

    union all

    -- SKILLS
    select
      'skill'::text,
      sk.id,
      sk.name,
      case
        when count(us.profile_id) = 0 then coalesce(sk.category, 'Compétence')
        else count(us.profile_id)::text || ' utilisateur(s)'
      end,
      null::text,
      (
        case when lower(sk.name) = q then 100 else 0 end
        + case when lower(sk.slug) = q then 98 else 0 end
        + case when lower(sk.name) like q || '%' then 80 else 0 end
        + case when lower(sk.slug) like q || '%' then 78 else 0 end
        + case when lower(sk.name) like '%' || q || '%' then 55 else 0 end
        + case when lower(coalesce(sk.category, '')) like '%' || q || '%' then 15 else 0 end
      )::numeric
    from public.skills sk
    left join public.user_skills us on us.skill_id = sk.id
    where kind in ('all', 'skills')
      and (
        lower(sk.name) like '%' || q || '%'
        or lower(sk.slug) like '%' || q || '%'
        or lower(coalesce(sk.category, '')) like '%' || q || '%'
      )
    group by sk.id, sk.name, sk.slug, sk.category

    union all

    -- SHORTS: permanent personal videos only.
    select
      'short'::text,
      s.id,
      coalesce(nullif(s.caption, ''), 'Short sans titre'),
      coalesce(
        nullif(pp.full_name, ''),
        case when pp.username is not null then '@' || pp.username else 'Créateur TCHAKA' end
      ),
      s.media_url,
      (
        case when lower(coalesce(s.caption, '')) like q || '%' then 80 else 0 end
        + case when lower(coalesce(s.caption, '')) like '%' || q || '%' then 50 else 0 end
        + case when s.created_at > now() - interval '7 days' then 10 else 0 end
      )::numeric
    from public.statuses s
    join public.public_profiles pp on pp.id = s.author_id
    where kind in ('all', 'shorts')
      and s.is_short = true
      and s.project_id is null
      and s.media_type = 'video'
      and lower(coalesce(s.caption, '')) like '%' || q || '%'

  )
  select
    r.result_type,
    r.id,
    r.title,
    r.subtitle,
    r.image_url,
    r.score
  from results r
  order by r.score desc, r.title asc
  limit lim;
end;
$$;

revoke all on function public.global_search(text, text, integer)
from public, anon;

grant execute on function public.global_search(text, text, integer)
to authenticated;

comment on function public.global_search(text, text, integer)
is 'TCHAKA global discovery across privacy-aware people, public projects, skills and public permanent Shorts.';
