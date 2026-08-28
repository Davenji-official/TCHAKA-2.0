-- TCHAKA 2.0 — Sprint 04
-- TCHAKA Maps: privacy-aware project and talent discovery.

alter table public.profiles
  add column if not exists map_visibility text not null default 'hidden',
  add column if not exists map_latitude double precision,
  add column if not exists map_longitude double precision;

alter table public.profiles
  drop constraint if exists profiles_map_visibility_check;

alter table public.profiles
  add constraint profiles_map_visibility_check
  check (map_visibility in ('hidden', 'approximate', 'public'));

alter table public.profiles
  drop constraint if exists profiles_map_latitude_check;

alter table public.profiles
  add constraint profiles_map_latitude_check
  check (map_latitude is null or map_latitude between -90 and 90);

alter table public.profiles
  drop constraint if exists profiles_map_longitude_check;

alter table public.profiles
  add constraint profiles_map_longitude_check
  check (map_longitude is null or map_longitude between -180 and 180);

alter table public.projects
  add column if not exists map_visibility text not null default 'hidden',
  add column if not exists map_latitude double precision,
  add column if not exists map_longitude double precision;

alter table public.projects
  drop constraint if exists projects_map_visibility_check;

alter table public.projects
  add constraint projects_map_visibility_check
  check (map_visibility in ('hidden', 'approximate', 'public'));

alter table public.projects
  drop constraint if exists projects_map_latitude_check;

alter table public.projects
  add constraint projects_map_latitude_check
  check (map_latitude is null or map_latitude between -90 and 90);

alter table public.projects
  drop constraint if exists projects_map_longitude_check;

alter table public.projects
  add constraint projects_map_longitude_check
  check (map_longitude is null or map_longitude between -180 and 180);

create index if not exists profiles_map_visibility_idx on public.profiles(map_visibility);
create index if not exists projects_map_visibility_idx on public.projects(map_visibility);

create or replace function public.map_discovery(
  p_type text default 'all',
  p_query text default '',
  p_limit integer default 200
)
returns table (
  result_type text,
  id uuid,
  title text,
  latitude double precision,
  longitude double precision,
  subtitle text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  kind text := lower(trim(coalesce(p_type, 'all')));
  q text := lower(trim(coalesce(p_query, '')));
  lim integer := least(greatest(coalesce(p_limit, 200), 1), 500);
  uid uuid := (select auth.uid());
begin
  if uid is null then
    raise exception 'Utilisateur non authentifié';
  end if;

  if kind not in ('all', 'people', 'projects') then
    kind := 'all';
  end if;

  return query
  with map_results as (
    select
      'person'::text as result_type,
      p.id,
      coalesce(nullif(p.full_name, ''), '@' || coalesce(p.username, 'Utilisateur')) as title,
      case when p.map_visibility = 'approximate' then round(p.map_latitude::numeric, 2)::double precision else p.map_latitude end as latitude,
      case when p.map_visibility = 'approximate' then round(p.map_longitude::numeric, 2)::double precision else p.map_longitude end as longitude,
      concat_ws(' • ', nullif(p.city, ''), nullif(p.country, '')) as subtitle
    from public.profiles p
    where kind in ('all', 'people')
      and p.map_visibility in ('approximate', 'public')
      and p.map_latitude is not null
      and p.map_longitude is not null
      and (
        q = '' or
        lower(coalesce(p.full_name, '')) like '%' || q || '%' or
        lower(coalesce(p.username, '')) like '%' || q || '%' or
        lower(coalesce(p.bio, '')) like '%' || q || '%'
      )
      and not exists (
        select 1 from public.blocked_users b
        where (b.blocker_id = uid and b.blocked_id = p.id)
           or (b.blocker_id = p.id and b.blocked_id = uid)
      )

    union all

    select
      'project'::text,
      p.id,
      p.title,
      case when p.map_visibility = 'approximate' then round(p.map_latitude::numeric, 2)::double precision else p.map_latitude end,
      case when p.map_visibility = 'approximate' then round(p.map_longitude::numeric, 2)::double precision else p.map_longitude end,
      concat_ws(' • ', nullif(p.city, ''), nullif(p.country, ''))
    from public.projects p
    where kind in ('all', 'projects')
      and p.visibility = 'public'
      and p.status = 'published'
      and p.map_visibility in ('approximate', 'public')
      and p.map_latitude is not null
      and p.map_longitude is not null
      and (
        q = '' or
        lower(coalesce(p.title, '')) like '%' || q || '%' or
        lower(coalesce(p.description, '')) like '%' || q || '%' or
        lower(coalesce(p.category, '')) like '%' || q || '%' or
        lower(coalesce(p.city, '')) like '%' || q || '%' or
        lower(coalesce(p.country, '')) like '%' || q || '%'
      )
      and not exists (
        select 1 from public.blocked_users b
        where (b.blocker_id = uid and b.blocked_id = p.creator_id)
           or (b.blocker_id = p.creator_id and b.blocked_id = uid)
      )
  )
  select * from map_results
  where latitude is not null and longitude is not null
  limit lim;
end;
$$;

revoke all on function public.map_discovery(text, text, integer) from public, anon;
grant execute on function public.map_discovery(text, text, integer) to authenticated;

-- Extend the existing public profile view without exposing hidden coordinates.
create or replace view public.public_profiles
with (security_invoker = true)
as
select
    p.id,
    p.username,
    p.full_name,
    p.avatar_url,
    p.bio,
    p.country,
    p.city,
    p.is_verified,
    p.is_premium,
    p.created_at,
    p.map_visibility
from public.profiles p;

grant select on public.public_profiles to authenticated;
