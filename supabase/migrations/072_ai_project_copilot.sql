-- TCHAKA 2.0 — Sprint 05
-- Real AI project copilot: quotas + structured project persistence.

alter table public.projects
  add column if not exists business_model text,
  add column if not exists ai_generated boolean not null default false,
  add column if not exists ai_objectives jsonb not null default '[]'::jsonb,
  add column if not exists ai_features jsonb not null default '[]'::jsonb,
  add column if not exists ai_target_users jsonb not null default '[]'::jsonb,
  add column if not exists ai_risks jsonb not null default '[]'::jsonb,
  add column if not exists ai_next_steps jsonb not null default '[]'::jsonb,
  add column if not exists ai_team_roles jsonb not null default '[]'::jsonb,
  add column if not exists ai_confidence_note text;

create index if not exists projects_ai_generated_idx
on public.projects(ai_generated);

create table if not exists public.ai_generation_usage (
    profile_id uuid primary key references public.profiles(id) on delete cascade,
    period_start date not null default date_trunc('month', now())::date,
    generations_used integer not null default 0,
    updated_at timestamptz not null default now(),
    constraint ai_generation_usage_non_negative check (generations_used >= 0)
);

alter table public.ai_generation_usage enable row level security;

drop policy if exists "ai_generation_usage_select_own"
on public.ai_generation_usage;

create policy "ai_generation_usage_select_own"
on public.ai_generation_usage
for select to authenticated
using (profile_id = auth.uid());

revoke all on public.ai_generation_usage from anon;
grant select on public.ai_generation_usage to authenticated;

create or replace function public.consume_ai_generation(
    p_monthly_limit integer default 10
)
returns table (
    allowed boolean,
    used integer,
    remaining integer,
    limit_value integer
)
language plpgsql
security definer
set search_path = ''
as $$
declare
    uid uuid := auth.uid();
    current_period date := date_trunc('month', now())::date;
    current_used integer;
    safe_limit integer := greatest(coalesce(p_monthly_limit, 10), 1);
begin
    if uid is null then
        raise exception 'Utilisateur non authentifié';
    end if;

    insert into public.ai_generation_usage (
        profile_id, period_start, generations_used
    )
    values (uid, current_period, 0)
    on conflict (profile_id)
    do update set
        period_start = excluded.period_start,
        generations_used = case
            when public.ai_generation_usage.period_start <> excluded.period_start
            then 0
            else public.ai_generation_usage.generations_used
        end,
        updated_at = now();

    select generations_used into current_used
    from public.ai_generation_usage
    where profile_id = uid
    for update;

    if current_used >= safe_limit then
        return query select false, current_used, 0, safe_limit;
        return;
    end if;

    update public.ai_generation_usage
    set generations_used = current_used + 1, updated_at = now()
    where profile_id = uid;

    return query
    select true, current_used + 1, safe_limit - current_used - 1, safe_limit;
end;
$$;

revoke all on function public.consume_ai_generation(integer) from public, anon;
grant execute on function public.consume_ai_generation(integer) to authenticated;

create or replace function public.get_ai_generation_usage(
    p_monthly_limit integer default 10
)
returns table (used integer, remaining integer, limit_value integer)
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
    uid uuid := auth.uid();
    current_period date := date_trunc('month', now())::date;
    current_used integer := 0;
    safe_limit integer := greatest(coalesce(p_monthly_limit, 10), 1);
begin
    if uid is null then
        raise exception 'Utilisateur non authentifié';
    end if;

    select coalesce(u.generations_used, 0)
    into current_used
    from public.ai_generation_usage u
    where u.profile_id = uid
      and u.period_start = current_period;

    return query
    select current_used, greatest(safe_limit - current_used, 0), safe_limit;
end;
$$;

revoke all on function public.get_ai_generation_usage(integer) from public, anon;
grant execute on function public.get_ai_generation_usage(integer) to authenticated;

create or replace function public.create_ai_project(
    p_title text,
    p_description text,
    p_problem_statement text,
    p_solution_description text,
    p_category text,
    p_country text,
    p_city text,
    p_business_model text,
    p_objectives jsonb default '[]'::jsonb,
    p_features jsonb default '[]'::jsonb,
    p_required_skills jsonb default '[]'::jsonb,
    p_team_roles jsonb default '[]'::jsonb,
    p_target_users jsonb default '[]'::jsonb,
    p_risks jsonb default '[]'::jsonb,
    p_next_steps jsonb default '[]'::jsonb,
    p_confidence_note text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
    uid uuid := auth.uid();
    project_id uuid;
    generated_slug text;
    skill_name text;
    skill_id uuid;
    clean_title text := trim(coalesce(p_title, ''));
begin
    if uid is null then
        raise exception 'Utilisateur non authentifié';
    end if;

    if char_length(clean_title) < 3 or char_length(clean_title) > 150 then
        raise exception 'Titre de projet invalide';
    end if;

    generated_slug := regexp_replace(lower(clean_title), '[^a-z0-9]+', '-', 'g');
    generated_slug := trim(both '-' from generated_slug);

    if generated_slug = '' then
        generated_slug := 'projet';
    end if;

    generated_slug := left(generated_slug, 150) || '-' ||
        substr(replace(gen_random_uuid()::text, '-', ''), 1, 12);

    insert into public.projects (
        creator_id, title, slug, description, problem_statement,
        solution_description, category, country, city, business_model,
        ai_generated, ai_objectives, ai_features, ai_target_users,
        ai_risks, ai_next_steps, ai_team_roles, ai_confidence_note,
        status, visibility, team_size
    )
    values (
        uid,
        clean_title,
        generated_slug,
        nullif(trim(coalesce(p_description, '')), ''),
        nullif(trim(coalesce(p_problem_statement, '')), ''),
        nullif(trim(coalesce(p_solution_description, '')), ''),
        nullif(trim(coalesce(p_category, '')), ''),
        nullif(trim(coalesce(p_country, '')), ''),
        nullif(trim(coalesce(p_city, '')), ''),
        nullif(trim(coalesce(p_business_model, '')), ''),
        true,
        coalesce(p_objectives, '[]'::jsonb),
        coalesce(p_features, '[]'::jsonb),
        coalesce(p_target_users, '[]'::jsonb),
        coalesce(p_risks, '[]'::jsonb),
        coalesce(p_next_steps, '[]'::jsonb),
        coalesce(p_team_roles, '[]'::jsonb),
        nullif(trim(coalesce(p_confidence_note, '')), ''),
        'draft',
        'public',
        greatest(1, least(100, coalesce(jsonb_array_length(p_team_roles), 0) + 1))
    )
    returning id into project_id;

    for skill_name in
        select trim(value)
        from jsonb_array_elements_text(
            case when jsonb_typeof(p_required_skills) = 'array'
                 then p_required_skills else '[]'::jsonb end
        ) value
    loop
        if skill_name <> '' then
            select s.id into skill_id
            from public.skills s
            where lower(s.name) = lower(skill_name)
               or lower(s.slug) = lower(skill_name)
            limit 1;

            if skill_id is not null then
                insert into public.project_skills(project_id, skill_id, required)
                values (project_id, skill_id, true)
                on conflict (project_id, skill_id)
                do update set required = true;
            end if;
        end if;
    end loop;

    return project_id;
end;
$$;

revoke all on function public.create_ai_project(
    text,text,text,text,text,text,text,text,
    jsonb,jsonb,jsonb,jsonb,jsonb,jsonb,jsonb,text
) from public, anon;

grant execute on function public.create_ai_project(
    text,text,text,text,text,text,text,text,
    jsonb,jsonb,jsonb,jsonb,jsonb,jsonb,jsonb,text
) to authenticated;
